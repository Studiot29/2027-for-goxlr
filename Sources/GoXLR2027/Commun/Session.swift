import Foundation
import GoXLRKit
import Observation

/// Ce que les interfaces (Miroir, Studio) lisent et appellent.
///
/// Elle enveloppe le `GoXLRStore` partagé et y ajoute ce qui est propre à l'app :
/// - l'état résumé (`phase`), avec la coupure qui garde le dernier état affiché ;
/// - la valeur locale d'un curseur pendant son glissement et l'envoi limité à ~30/s ;
/// - un mode « à sec » (aucune commande envoyée, tout est noté dans `journal`) pour les essais,
///   les captures et l'autotest.
@MainActor
@Observable
final class AppSession {
    enum Phase: Equatable {
        /// Première connexion en cours.
        case starting
        case engineUnreachable(String)
        case noDevice
        case ready
        /// Le moteur répond, un appareil est peut-être là, mais son état ne se lit pas.
        case unreadable(String)
        /// Le moteur a disparu ou son état ne se lit plus : on garde le dernier état, grisé.
        /// Le texte est le message du bandeau.
        case stale(String)
    }

    let store: GoXLRStore?
    /// Vrai : aucune commande ne part vers le moteur.
    let dryRun: Bool
    /// État figé, pour la démonstration et l'autotest (sans moteur).
    private let fixture: DaemonStatus?
    /// Gestionnaire du moteur embarqué : son message remplace celui de la connexion quand le
    /// moteur n'a pas pu démarrer.
    var engine: EngineManager?
    /// Impose une phase (captures des états d'erreur).
    var forcedPhase: Phase?

    /// Commandes demandées par l'interface, dans l'ordre (les 500 dernières).
    private(set) var journal: [GoXLRCommand] = []
    private var overrides: [String: Double] = [:]
    private var localError: String?
    private var lastReason: String?
    /// Niveau du micro, de 0 à 1 (−60 dB à 0 dB).
    private(set) var micLevel: Double = 0

    @ObservationIgnored private var clearTasks: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private var errorTask: Task<Void, Never>?
    @ObservationIgnored private let throttle = ThrottledSender()

    init(store: GoXLRStore, dryRun: Bool = false) {
        self.store = store
        self.dryRun = dryRun
        fixture = nil
        throttle.sink = { [weak self] in self?.perform($0) }
    }

    /// Session sans moteur, sur un état figé.
    init(fixture: DaemonStatus) {
        store = nil
        dryRun = true
        self.fixture = fixture
        throttle.sink = { [weak self] in self?.perform($0) }
    }

    // MARK: Lecture

    var status: DaemonStatus? { store?.status ?? fixture }

    var mixer: MixerStatus? {
        if let store { return store.mixer }
        guard let mixers = fixture?.mixers, let key = mixers.keys.sorted().first else { return nil }
        return mixers[key]
    }

    var capabilities: DeviceCapabilities? { mixer?.capabilities }
    var profiles: [String] { status?.files.profiles ?? [] }
    var micProfiles: [String] { status?.files.micProfiles ?? [] }

    var phase: Phase {
        if let forcedPhase { return forcedPhase }
        guard let store else { return mixer == nil ? .noDevice : .ready }
        // Deux cas seulement sont nommés à part « prêt » : tout autre cas (présent ou à venir)
        // retombe sur l'état de la connexion et sur la présence d'un dernier état lu.
        switch store.availability {
        case .ready:
            return .ready
        case .noDevice:
            return .noDevice
        case .stateUnreadable:
            let detail = store.lastError ?? L("État du moteur illisible.", "Engine state unreadable.")
            return store.mixer != nil ? .stale(L("L’état du moteur ne se lit plus. Dernier état lu affiché.", "The engine state can no longer be read. Showing the last state read.")) : .unreadable(detail)
        default:
            var reason = lastReason ?? ""
            if case let .disconnected(why) = store.connection { reason = why }
            if store.mixer != nil { return .stale(L("Connexion au moteur perdue. Dernier état affiché, nouvel essai en cours…", "Connection to the engine lost. Showing the last state, retrying…")) }
            if engine?.isStarting == true { return .starting }
            if let failure = engine?.failure { return .engineUnreachable(failure) }
            if case .disconnected = store.connection { return .engineUnreachable(reason) }
            return lastReason == nil ? .starting : .engineUnreachable(reason)
        }
    }

    /// À appeler quand `store.connection` change : garde la raison de la dernière coupure, pour
    /// que l'écran « moteur injoignable » ne clignote pas entre deux tentatives.
    func connectionChanged(_ connection: GoXLRStore.Connection) {
        switch connection {
        case let .disconnected(reason): lastReason = reason
        case .connected: lastReason = nil
        default: break
        }
    }

    /// Vrai quand une action peut partir (appareil présent et état à jour).
    var isLive: Bool { phase == .ready }

    /// Dernière erreur à montrer (refus local ou refus du moteur).
    var lastError: String? { localError ?? store?.lastError }

    /// Raison pour laquelle l'appareil ne sait pas faire `command`, ou `nil`.
    func reason(for command: GoXLRCommand) -> String? {
        capabilities?.unavailabilityReason(for: command)
    }

    // MARK: Actions

    /// Envoie une commande (ou la note seulement, en mode à sec). Refusée hors de la phase `ready`.
    func perform(_ command: GoXLRCommand) {
        guard isLive else { return }
        if let reason = reason(for: command) {
            report(reason)
            return
        }
        journal.append(command)
        if journal.count > 500 { journal.removeFirst(journal.count - 500) }
        guard !dryRun, let store else { return }
        store.perform(command)
    }

    func report(_ message: String) {
        localError = message
        errorTask?.cancel()
        errorTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.localError = nil
        }
    }

    func clearJournal() { journal.removeAll() }

    // MARK: Curseurs

    /// Valeur à afficher : celle du glissement en cours si elle existe, sinon la vraie.
    func live(_ key: String, _ real: Double) -> Double {
        overrides[key] ?? real
    }

    /// Un pas de glissement : la valeur locale s'affiche tout de suite, la commande part à ~30/s.
    /// La valeur locale s'efface 0,7 s après le dernier pas : l'état du moteur reprend la main.
    func drag(_ key: String, _ value: Double, _ command: GoXLRCommand) {
        guard isLive else { return }
        if let reason = reason(for: command) {
            report(reason)
            return
        }
        overrides[key] = value
        throttle.submit(key, command)
        clearTasks[key]?.cancel()
        clearTasks[key] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            self?.overrides[key] = nil
            self?.clearTasks[key] = nil
        }
    }

    /// Envoi limité sans valeur locale (couleurs choisies dans le nuancier du système).
    func throttled(_ key: String, _ command: GoXLRCommand) {
        guard isLive else { return }
        if let reason = reason(for: command) {
            report(reason)
            return
        }
        throttle.submit(key, command)
    }

    // MARK: Niveau du micro

    /// Relit le niveau du micro en boucle (à lancer dans un `.task`, s'arrête à l'annulation).
    func pollMicLevel() async {
        while !Task.isCancelled {
            if let store {
                if isLive, let db = try? await store.micLevel() {
                    micLevel = max(0, min(1, (db + 60) / 60))
                } else if micLevel != 0 {
                    micLevel = 0
                }
            } else if micLevel != 0.64 {
                micLevel = 0.64
            }
            try? await Task.sleep(for: .milliseconds(70))
        }
    }
}
