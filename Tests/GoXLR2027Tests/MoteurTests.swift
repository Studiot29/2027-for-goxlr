import Darwin
import Foundation
import GoXLRKit
import Testing
@testable import GoXLR2027

// Tests du gestionnaire du moteur avec un faux moteur : un script qui répond en HTTP sur un port
// libre de la boucle locale. Aucun vrai moteur n'est lancé ni contacté : chaque test a son port et
// sa propre prise locale (jamais `/tmp/goxlr.socket`).

/// Dossier de travail d'un test : le faux moteur, ses traces, un port libre.
private struct Banc {
    let dossier: URL
    let port: Int

    init() throws {
        dossier = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("faux-moteur-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        port = try Self.portLibre()
    }

    var endpoint: DaemonEndpoint { DaemonEndpoint(port: port) }
    var arguments: URL { dossier.appendingPathComponent("arguments.txt") }
    var arret: URL { dossier.appendingPathComponent("arret.txt") }

    /// Faux moteur : note ses arguments, répond à tout GET, et sort proprement sur SIGINT en
    /// laissant une trace.
    func fauxMoteur() throws -> URL {
        try script("""
        #!/usr/bin/python3
        import http.server, signal, sys
        open(\(quote(arguments.path)), "w").write(" ".join(sys.argv[1:]))
        port = int(sys.argv[sys.argv.index("--http-port") + 1])
        class Reponse(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                self.send_response(200)
                self.send_header("Content-Length", "2")
                self.end_headers()
                self.wfile.write(b"{}")
            def log_message(self, *a):
                pass
        def sortir(*a):
            open(\(quote(arret.path)), "w").write("SIGINT")
            sys.exit(0)
        signal.signal(signal.SIGINT, sortir)
        http.server.HTTPServer(("127.0.0.1", port), Reponse).serve_forever()
        """)
    }

    func script(_ texte: String, nom: String = "goxlr-daemon") throws -> URL {
        let url = dossier.appendingPathComponent(nom)
        try texte.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    func configuration(_ executable: URL?) -> EngineManager.Configuration {
        var configuration = EngineManager.Configuration()
        configuration.endpoint = endpoint
        configuration.executable = executable
        configuration.ipcSocketPath = nil
        configuration.probeTimeout = 0.5
        configuration.startTimeout = .seconds(10)
        configuration.stopTimeout = 5
        configuration.restartDelay = .milliseconds(100)
        return configuration
    }

    func repond() async -> Bool { await EngineManager.responds(endpoint, timeout: 0.5) }

    private func quote(_ text: String) -> String { "\"\(text)\"" }

    private static func portLibre() throws -> Int {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(descriptor) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(descriptor, $0, length) == 0 && getsockname(descriptor, $0, &length) == 0
            }
        }
        guard bound else { throw POSIXError(.EADDRNOTAVAIL) }
        return Int(UInt16(bigEndian: address.sin_port))
    }
}

private struct AttenteDepassee: Error, CustomStringConvertible { let description: String }

@MainActor
private func guetter(_ quoi: String, max: Duration = .seconds(10), _ condition: () async -> Bool) async throws {
    let fin = ContinuousClock.now + max
    while !(await condition()) {
        if ContinuousClock.now > fin { throw AttenteDepassee(description: "pas arrivé à temps : \(quoi)") }
        try await Task.sleep(for: .milliseconds(50))
    }
}

private func enVie(_ pid: Int32) -> Bool { kill(pid, 0) == 0 }

@MainActor
@Suite("Gestionnaire du moteur", .serialized)
struct MoteurTests {
    @Test func optionsDuMoteur() {
        // `--disable-tray false` cache l'icône du moteur (valeur copiée dans « montrer l'icône ») ;
        // jamais `--start-ui`.
        #expect(EngineManager.arguments(port: 14564) == ["--http-port", "14564", "--disable-tray", "false"])
    }

    @Test func moteurDejaLa_rienNestLanceNiArrete() async throws {
        let banc = try Banc()
        // Le moteur « de l'utilisateur » : lancé par le test, pas par le gestionnaire.
        let autre = Process()
        autre.executableURL = try banc.fauxMoteur()
        autre.arguments = ["--http-port", String(banc.port)]
        try autre.run()
        defer { autre.terminate() }
        try await guetter("le moteur déjà là répond") { await banc.repond() }

        let temoin = banc.dossier.appendingPathComponent("lance.txt")
        let piege = try banc.script("#!/bin/sh\ntouch '\(temoin.path)'\n", nom: "piege")
        let moteur = EngineManager(configuration: banc.configuration(piege))
        await moteur.start()
        #expect(moteur.state == .external)
        #expect(moteur.processIdentifier == nil)
        #expect(!FileManager.default.fileExists(atPath: temoin.path))

        moteur.stop()
        #expect(moteur.state == .external)
        #expect(autre.isRunning)
        #expect(await banc.repond())
    }

    @Test func aucunMoteur_leMoteurEmbarqueEstLancePuisArrete() async throws {
        let banc = try Banc()
        let moteur = EngineManager(configuration: banc.configuration(try banc.fauxMoteur()))
        var pret = 0
        moteur.onEmbeddedReady = { pret += 1 }
        await moteur.start()
        #expect(moteur.state == .embedded)
        #expect(pret == 1)
        let pid = try #require(moteur.processIdentifier)
        #expect(try String(contentsOf: banc.arguments, encoding: .utf8) == "--http-port \(banc.port) --disable-tray false")

        moteur.stop()
        #expect(moteur.state == .stopped)
        #expect(!enVie(pid))
        // Arrêt propre : le moteur a reçu SIGINT et a eu le temps de ranger.
        #expect(try String(contentsOf: banc.arret, encoding: .utf8) == "SIGINT")
        #expect(!(await banc.repond()))
        // Après la fermeture, plus rien n'est lancé.
        await moteur.start()
        #expect(moteur.state == .stopped)
    }

    @Test func moteurQuiTombe_estRelance() async throws {
        let banc = try Banc()
        let moteur = EngineManager(configuration: banc.configuration(try banc.fauxMoteur()))
        await moteur.start()
        let premier = try #require(moteur.processIdentifier)
        kill(premier, SIGKILL)
        try await guetter("le moteur est relancé") {
            moteur.state == .embedded && moteur.processIdentifier != nil && moteur.processIdentifier != premier
        }
        #expect(await banc.repond())
        moteur.stop()
        #expect(!(await banc.repond()))
    }

    @Test func moteurQuiSortAuDemarrage_messageClair() async throws {
        let banc = try Banc()
        let casse = try banc.script("#!/bin/sh\necho 'The GoXLR Daemon is already running.' >&2\nexit 3\n")
        let moteur = EngineManager(configuration: banc.configuration(casse))
        await moteur.start()
        try await guetter("l'échec est connu") { moteur.failure != nil }
        let message = try #require(moteur.failure)
        #expect(message.contains("s’est arrêté au démarrage (code 3)"))
        #expect(message.contains("The GoXLR Daemon is already running."))
    }

    @Test func moteurMuet_estArreteAvecUnMessage() async throws {
        let banc = try Banc()
        let pidFile = banc.dossier.appendingPathComponent("pid.txt")
        let muet = try banc.script("#!/bin/sh\necho $$ > '\(pidFile.path)'\nexec sleep 60\n")
        var configuration = banc.configuration(muet)
        configuration.startTimeout = .seconds(1)
        let moteur = EngineManager(configuration: configuration)
        await moteur.start()
        let message = try #require(moteur.failure)
        #expect(message.contains("ne répond pas sur localhost:\(banc.port) après 1 s"))
        let pid = try #require(Int32(try String(contentsOf: pidFile, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(!enVie(pid))
    }

    @Test func moteurIntrouvable_messageClair() async throws {
        let banc = try Banc()
        let moteur = EngineManager(configuration: banc.configuration(nil))
        await moteur.start()
        #expect(moteur.failure?.contains("introuvable") == true)
    }

    @Test func modeASec_rienNestLance() async throws {
        let banc = try Banc()
        var configuration = banc.configuration(try banc.fauxMoteur())
        configuration.launchAllowed = false
        let moteur = EngineManager(configuration: configuration)
        await moteur.start()
        #expect(moteur.failure?.contains("Mode à sec") == true)
        #expect(!FileManager.default.fileExists(atPath: banc.arguments.path))
    }

    @Test func autreMoteurSansHTTP_pasDeSecondMoteur() async throws {
        let banc = try Banc()
        // Une prise locale qui écoute : un moteur est en vie, même s'il ne répond pas en HTTP.
        let chemin = "/tmp/fm-\(banc.port).socket"
        let prise = socket(AF_UNIX, SOCK_STREAM, 0)
        defer {
            close(prise)
            unlink(chemin)
        }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: Array(chemin.utf8)) }
        let ecoute = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(prise, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) == 0 && listen(prise, 1) == 0
            }
        }
        try #require(ecoute)

        var configuration = banc.configuration(try banc.fauxMoteur())
        configuration.ipcSocketPath = chemin
        let moteur = EngineManager(configuration: configuration)
        await moteur.start()
        #expect(moteur.failure?.contains("ne lance pas de second moteur") == true)
        #expect(!FileManager.default.fileExists(atPath: banc.arguments.path))
        #expect(!EngineManager.socketAccepts("/tmp/fm-\(banc.port)-absente.socket"))
    }
}

@Suite("Licences")
struct LicencesTests {
    /// Les textes complets du moteur sont trouvés et la mention d'indépendance est celle convenue.
    @Test func textesComplets() {
        #expect(Licences.complete)
        #expect(Licences.engine.hasPrefix("MIT License"))
        #expect(Licences.engine.contains("Copyright (c) 2022 - 2024 Craig McLure, Nathan Adams"))
        #expect(Licences.engine.hasSuffix("SOFTWARE."))
        #expect(Licences.thirdParty.hasPrefix("Copyright 2022 Music Tribe Brands CA Ltd."))
        #expect(Licences.fullText.contains(Licences.engine) && Licences.fullText.contains(Licences.thirdParty))
        #expect(Licences.disclaimer == "Application indépendante, non affiliée à TC-Helicon ni à Music Tribe. GoXLR est une marque de son propriétaire.")
        #expect(Licences.app.contains("MIT"))
    }
}
