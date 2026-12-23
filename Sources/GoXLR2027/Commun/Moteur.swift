import Darwin
import Foundation
import GoXLRKit
import Observation

/// Gestionnaire du moteur (GoXLR Utility) embarqué dans l'app.
///
/// Au lancement : si un moteur répond déjà sur `endpoint`, l'app s'en sert et ne lance rien.
/// Sinon elle lance le `goxlr-daemon` rangé dans `Contents/Helpers`, le surveille (relance s'il
/// tombe), et l'arrête à la fermeture. Un moteur que l'app n'a pas lancé n'est jamais arrêté.
///
/// Deux moteurs se disputeraient l'appareil USB : rien n'est lancé tant qu'un autre moteur est en
/// vie, même s'il ne répond pas en HTTP (sa prise locale `/tmp/goxlr.socket` sert de témoin).
@MainActor
@Observable
final class EngineManager {
    enum State: Equatable {
        case idle
        /// Recherche d'un moteur déjà lancé.
        case checking
        /// Un moteur tournait déjà : l'app s'en sert et ne l'arrêtera pas.
        case external
        /// Moteur embarqué lancé, pas encore prêt.
        case launching
        /// Moteur embarqué lancé par l'app, et qui répond.
        case embedded
        /// Rien ne marche : le texte est le message à montrer.
        case failed(String)
        /// Moteur embarqué arrêté par l'app (fermeture).
        case stopped
    }

    struct Configuration {
        var endpoint = DaemonEndpoint()
        /// Le `goxlr-daemon` à lancer. `goxlr-defaults` doit être dans le même dossier : le moteur
        /// l'y cherche pour poser les profils par défaut.
        var executable: URL? = EngineManager.bundledDaemon
        /// Faux : l'app ne lance jamais de moteur (mode à sec).
        var launchAllowed = true
        /// Prise locale du moteur : si elle accepte une connexion, un moteur est en vie.
        var ipcSocketPath: String? = "/tmp/goxlr.socket"
        var probeTimeout: TimeInterval = 1.5
        var startTimeout: Duration = .seconds(20)
        /// Temps laissé au moteur pour s'arrêter de lui-même avant d'insister.
        var stopTimeout: TimeInterval = 8
        var restartDelay: Duration = .seconds(2)
        /// Relances de suite permises ; le compte repart de zéro après `stableAfter` sans chute.
        var maxRestarts = 3
        var stableAfter: Duration = .seconds(60)
    }

    /// Options du moteur (lues dans `daemon/src/cli.rs` et `main.rs` de GoXLR Utility 1.2.4) :
    /// - `--disable-tray false` : pas d'icône du moteur dans la barre des menus. La valeur est
    ///   copiée telle quelle dans « montrer l'icône » (`show_tray.store(override_tray)`), donc
    ///   c'est bien `false` qui la cache, malgré le nom de l'option ;
    /// - `--start-ui` n'est pas passé : l'interface web ne s'ouvre pas (sauf si le réglage
    ///   `open_ui_on_launch` du moteur est activé par l'utilisateur, aucune option ne le contredit) ;
    /// - le démarrage à l'ouverture de session n'existe que par la commande `SetAutoStart`, que
    ///   l'app n'envoie jamais.
    nonisolated static func arguments(port: Int) -> [String] {
        ["--http-port", String(port), "--disable-tray", "false"]
    }

    /// Le moteur rangé dans le bundle de l'app (`Contents/Helpers/goxlr-daemon`).
    nonisolated static var bundledDaemon: URL? {
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/goxlr-daemon")
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    let configuration: Configuration
    private(set) var state: State = .idle {
        didSet {
            guard state != oldValue else { return }
            FileHandle.standardError.write(Data("[moteur] \(Self.describe(state))\n".utf8))
        }
    }

    /// Numéro du processus du moteur embarqué, s'il tourne.
    var processIdentifier: Int32? { process.flatMap { $0.isRunning ? $0.processIdentifier : nil } }

    /// Message à montrer quand le moteur n'a pas pu démarrer.
    var failure: String? {
        if case let .failed(message) = state { return message }
        return nil
    }

    /// Vrai tant que l'app cherche ou lance le moteur.
    var isStarting: Bool { state == .idle || state == .checking || state == .launching }

    /// Appelé quand le moteur embarqué vient de démarrer.
    @ObservationIgnored var onEmbeddedReady: (() -> Void)?

    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var output = OutputTail()
    /// Vrai dès que `stop` a été appelé : plus rien n'est lancé ensuite.
    @ObservationIgnored private var closed = false
    @ObservationIgnored private var restarts = 0
    @ObservationIgnored private var readyAt: ContinuousClock.Instant?

    init(configuration: Configuration = Configuration()) {
        self.configuration = configuration
    }

    private var address: String { "\(configuration.endpoint.host):\(configuration.endpoint.port)" }

    // MARK: Démarrage

    /// Cherche un moteur déjà lancé ; à défaut, lance le moteur embarqué et attend qu'il réponde.
    func start() async {
        guard process == nil, state != .checking, state != .launching, !closed else { return }
        state = .checking
        let found = await responds()
        guard !closed else { return }
        if found {
            state = .external
            return
        }
        if let path = configuration.ipcSocketPath, Self.socketAccepts(path) {
            state = .failed(L("Un moteur GoXLR tourne déjà sur ce Mac, mais il ne répond pas sur \(address) (serveur web coupé ou autre port). L’app ne lance pas de second moteur : quittez l’autre, puis relancez l’app.", "A GoXLR engine is already running on this Mac, but it isn’t responding on \(address) (web server off, or another port). The app won’t start a second engine: quit the other one, then relaunch the app."))
            return
        }
        guard configuration.launchAllowed else {
            state = .failed(L("Mode à sec : aucun moteur ne répond sur \(address) et l’app n’en lance pas.", "Dry-run mode: no engine is responding on \(address) and the app doesn’t start one."))
            return
        }
        guard let executable = configuration.executable, FileManager.default.isExecutableFile(atPath: executable.path) else {
            state = .failed(L("Le moteur embarqué est introuvable dans l’app. Réinstallez « \(AppName.full) », ou lancez GoXLR Utility vous-même.", "The built-in engine is missing from the app. Reinstall “\(AppName.full)”, or start GoXLR Utility yourself."))
            return
        }
        await launch(executable)
    }

    private func launch(_ executable: URL) async {
        let process = Process()
        let output = OutputTail()
        let pipe = Pipe()
        process.executableURL = executable
        process.arguments = Self.arguments(port: configuration.endpoint.port)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
            } else {
                output.append(data)
            }
        }
        let identity = ObjectIdentifier(process)
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor in await self?.ended(identity) }
        }
        do {
            try process.run()
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            state = .failed(L("Le moteur embarqué n’a pas pu être lancé : \(error.localizedDescription)", "The built-in engine could not be started: \(error.localizedDescription)"))
            return
        }
        self.process = process
        self.output = output
        state = .launching

        let deadline = ContinuousClock.now + configuration.startTimeout
        while ContinuousClock.now < deadline {
            // Processus fini, arrêt demandé ou autre lancement : `ended` ou `stop` décide de la suite.
            guard self.process === process, process.isRunning else { return }
            if await responds() {
                guard self.process === process, process.isRunning else { return }
                readyAt = .now
                state = .embedded
                onEmbeddedReady?()
                return
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        guard self.process === process else { return }
        // Jamais prêt : on ne laisse pas tourner un moteur muet.
        self.process = nil
        halt(process)
        state = .failed(L("Le moteur embarqué a été lancé, mais ne répond pas sur \(address) après \(configuration.startTimeout.components.seconds) s.\(output.summary)", "The built-in engine was started, but isn’t responding on \(address) after \(configuration.startTimeout.components.seconds) s.\(output.summary)"))
    }

    // MARK: Surveillance

    /// Le moteur embarqué s'est arrêté sans que l'app le demande.
    private func ended(_ identity: ObjectIdentifier) async {
        guard let ended = process, ObjectIdentifier(ended) == identity else { return }
        process = nil
        let wasReady = state == .embedded
        let stable = readyAt.map { ContinuousClock.now - $0 >= configuration.stableAfter } ?? false
        readyAt = nil
        // Un autre moteur répond (lancé entre-temps, ou arrivé avant le nôtre) : on s'en sert.
        if await responds() {
            guard process == nil, !closed else { return }
            state = .external
            return
        }
        guard process == nil, !closed else { return }
        if stable { restarts = 0 }
        if wasReady, restarts < configuration.maxRestarts {
            restarts += 1
            state = .idle
            try? await Task.sleep(for: configuration.restartDelay)
            await start()
            return
        }
        let how = ended.terminationReason == .uncaughtSignal ? "signal \(ended.terminationStatus)" : "code \(ended.terminationStatus)"
        let when = wasReady ? L("s’est arrêté plusieurs fois de suite", "stopped several times in a row") : L("s’est arrêté au démarrage", "stopped at startup")
        state = .failed(L("Le moteur embarqué \(when) (\(how)).\(output.summary)", "The built-in engine \(when) (\(how)).\(output.summary)"))
    }

    // MARK: Arrêt

    /// Arrête le moteur embarqué si c'est l'app qui l'a lancé ; ne touche jamais à un autre moteur.
    /// Attend la fin du processus : à appeler à la fermeture de l'app.
    func stop() {
        closed = true
        guard let process else { return }
        self.process = nil
        readyAt = nil
        halt(process)
        state = .stopped
    }

    /// Arrêt en trois temps : SIGINT (le moteur range l'appareil puis sort, c'est son Ctrl+C),
    /// puis SIGTERM, puis SIGKILL si rien n'y fait.
    private func halt(_ process: Process) {
        guard process.isRunning else { return }
        process.interrupt()
        if Self.wait(process, configuration.stopTimeout) { return }
        process.terminate()
        if Self.wait(process, 2) { return }
        kill(process.processIdentifier, SIGKILL)
        _ = Self.wait(process, 2)
    }

    private static func wait(_ process: Process, _ seconds: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while process.isRunning, Date() < deadline { usleep(50_000) }
        return !process.isRunning
    }

    // MARK: Sondes

    private func responds() async -> Bool {
        await Self.responds(configuration.endpoint, timeout: configuration.probeTimeout)
    }

    /// Vrai si quelque chose répond en HTTP à l'adresse du moteur (n'importe quelle réponse).
    nonisolated static func responds(_ endpoint: DaemonEndpoint, timeout: TimeInterval) async -> Bool {
        var request = URLRequest(url: endpoint.statusURL)
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        return (try? await probeSession.data(for: request)) != nil
    }

    private nonisolated static let probeSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    /// Vrai si une prise locale (socket Unix) accepte une connexion : un moteur l'écoute.
    nonisolated static func socketAccepts(_ path: String) -> Bool {
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return false }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes) }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) == 0
            }
        }
    }

    private static func describe(_ state: State) -> String {
        switch state {
        case .idle: "en attente"
        case .checking: "recherche d'un moteur déjà lancé"
        case .external: "un moteur répondait déjà : utilisé tel quel, rien n'est lancé"
        case .launching: "lancement du moteur embarqué"
        case .embedded: "moteur embarqué prêt"
        case let .failed(message): "échec : \(message)"
        case .stopped: "moteur embarqué arrêté"
        }
    }
}

/// Les dernières lignes écrites par le moteur, pour le message d'erreur.
private final class OutputTail: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func append(_ more: Data) {
        lock.withLock {
            data.append(more)
            if data.count > 4096 { data = data.suffix(4096) }
        }
    }

    /// « Dernier message : … », ou rien si le moteur n'a rien écrit.
    var summary: String {
        let text = lock.withLock { String(decoding: data, as: UTF8.self) }
        guard let last = text.split(whereSeparator: \.isNewline).last(where: { !$0.allSatisfy(\.isWhitespace) }) else { return "" }
        return L(" Dernier message : \(last.prefix(160))", " Last message: \(last.prefix(160))")
    }
}
