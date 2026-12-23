import AppKit
import GoXLRKit
import SwiftUI

/// Rend les écrans de Miroir et de Studio en PNG, hors écran, dans la langue courante
/// (français, ou `GOXLR2027_LANGUE=en`). Le moteur n'est que lu : la session est « à sec ».
@MainActor
enum Capture {
    static func run(directory: String) async -> Int32 {
        let folder = URL(fileURLWithPath: directory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let endpoint = DaemonEndpoint()
        let router = InterfaceRouter(endpoint: endpoint)
        var source = "moteur"
        let session: AppSession
        if ProcessInfo.processInfo.environment["GOXLR2027_FIXTURE"] != nil, let status = Fixture.bundled {
            session = AppSession(fixture: status)
            source = "jeu d'essai"
        } else {
            let store = GoXLRStore(endpoint: endpoint)
            store.start()
            for _ in 0..<40 where store.availability != .ready { try? await Task.sleep(for: .milliseconds(100)) }
            if store.availability == .ready {
                print("Niveau micro brut : \((try? await store.micLevel()).map { "\($0) dB" } ?? "non lu")")
                session = AppSession(store: store, dryRun: true)
            } else if let status = Fixture.bundled {
                session = AppSession(fixture: status)
                source = "jeu d'essai (moteur injoignable)"
            } else {
                print("Ni moteur ni jeu d'essai : rien à rendre.")
                return 1
            }
        }
        let meter = Task { await session.pollMicLevel() }
        try? await Task.sleep(for: .milliseconds(400))
        meter.cancel()
        print("Source de l'état : \(source) ; niveau micro lu : \(session.micLevel)")
        print("Langue des captures : \(LanguageCenter.language.rawValue)")

        typealias Shot = (name: String, phase: AppSession.Phase?, setup: (MiroirState) -> Void)
        let shots: [Shot] = [
            ("mixeur", nil, { _ in }),
            ("micro", nil, { $0.screen = .mic }),
            ("routage", nil, { $0.screen = .route }),
            ("lumiere", nil, { $0.screen = .light }),
            ("lumiere-bouton", nil, { $0.screen = .light; $0.lightSelection = .mute(.b); $0.previewLit = true }),
            ("profils", nil, { $0.screen = .prof }),
            ("reglages", nil, { $0.screen = .set }),
            ("mixeur-cough", nil, { $0.selection = .cough }),
            ("mixeur-canal", nil, { $0.selection = .channel(.lineIn) }),
            ("panneau-rapide", nil, { $0.menuOpen = true }),
            ("feuille-fethead", nil, { $0.screen = .mic; $0.sheet = .fethead }),
            ("etat-moteur-injoignable", .engineUnreachable("Could not connect to the server."), { _ in }),
            ("etat-pas-d-appareil", .noDevice, { _ in }),
            ("etat-illisible", .unreadable(L("État du moteur illisible : champ « mixers » inattendu.", "Engine state unreadable: unexpected “mixers” field.")), { _ in }),
            ("etat-coupure", .stale(L("Connexion au moteur perdue. Dernier état affiché, nouvel essai en cours…", "Connection to the engine lost. Showing the last state, retrying…")), { _ in }),
        ]
        var failures = 0
        /// `GOXLR2027_CAPTURE_SEUL=miroir` ou `studio` : ne rend que cette interface.
        let only = ProcessInfo.processInfo.environment["GOXLR2027_CAPTURE_SEUL"]
        func write(_ image: CGImage?, _ name: String) {
            let url = folder.appendingPathComponent(name)
            if let image, let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
               (try? data.write(to: url)) != nil {
                print("écrit \(url.path)")
            } else {
                print("ÉCHEC \(url.path)")
                failures += 1
            }
        }

        // Studio. Le menu est posé sous le bouton « source » du fader B (sa place dans la scène).
        typealias StudioShot = (name: String, phase: AppSession.Phase?, setup: (StudioState) -> Void)
        let sourceButton = CGRect(x: 424, y: 70, width: 148, height: 44)
        let studioShots: [StudioShot] = [
            ("mixeur", nil, { _ in }),
            ("micro", nil, { $0.screen = .mic }),
            ("routage", nil, { $0.screen = .route }),
            ("eclairage", nil, { $0.screen = .light }),
            ("eclairage-bouton", nil, { $0.screen = .light; $0.lightSelection = .button(.fader2Mute) }),
            ("profils", nil, { $0.screen = .prof }),
            ("reglages", nil, { $0.screen = .set }),
            ("menu-source", nil, { $0.menu = StudioState.MenuRequest(kind: .source(.b), anchor: sourceButton) }),
            ("panneau-rapide", nil, { $0.panel = true }),
            ("feuille-licences", nil, { $0.screen = .set; $0.sheet = true }),
            ("etat-moteur-injoignable", .engineUnreachable("Could not connect to the server."), { _ in }),
            ("etat-pas-d-appareil", .noDevice, { _ in }),
            ("etat-illisible", .unreadable(L("État du moteur illisible : champ « mixers » inattendu.", "Engine state unreadable: unexpected “mixers” field.")), { _ in }),
            ("etat-coupure", .stale(L("Connexion au moteur perdue. Dernier état affiché, nouvel essai en cours…", "Connection to the engine lost. Showing the last state, retrying…")), { _ in }),
        ]
        for shot in studioShots where only == nil || only == "studio" {
            for dark in [false, true] {
                let state = StudioState()
                shot.setup(state)
                session.forcedPhase = shot.phase
                let view = StudioScene(session: session, state: state, router: router, appearance: dark ? "sombre" : "clair")
                    .environment(\.studio, StudioPalette(dark: dark))
                    .environment(\.plainGlass, true)
                    .environment(\.colorScheme, dark ? .dark : .light)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                write(renderer.cgImage, "studio-\(shot.name)-\(dark ? "sombre" : "clair").png")
            }
        }

        for shot in shots where only == nil || only == "miroir" {
            for dark in [false, true] {
                let state = MiroirState()
                shot.setup(state)
                session.forcedPhase = shot.phase
                let palette = Palette(dark: dark, accentHex: MiroirScene.accentHex(session))
                let view = MiroirScene(session: session, state: state, router: router)
                    .environment(\.palette, palette)
                    .environment(\.plainGlass, true)
                    .environment(\.colorScheme, dark ? .dark : .light)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                write(renderer.cgImage, "miroir-\(shot.name)-\(dark ? "sombre" : "clair").png")
            }
        }
        session.forcedPhase = nil
        if !session.journal.isEmpty {
            print("ANOMALIE : \(session.journal.count) commande(s) demandée(s) pendant les captures.")
            failures += 1
        }
        return failures == 0 ? 0 : 1
    }
}
