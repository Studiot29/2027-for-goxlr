import AppKit
import GoXLRKit
import SwiftUI

/// L'app : une fenêtre, un seul `GoXLRStore` partagé par toutes les interfaces.
///
/// Variables d'environnement (essais) :
/// - `GOXLR2027_A_SEC=1` : aucune commande ne part vers le moteur (lecture seule) ;
/// - `GOXLR2027_DEMO=/chemin/etat.json` : pas de moteur, l'app montre cet état figé.
struct GoXLR2027App: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var store: GoXLRStore?
    @State private var session: AppSession
    @State private var router: InterfaceRouter

    init() {
        let environment = ProcessInfo.processInfo.environment
        let endpoint = DaemonEndpoint()
        if let path = environment["GOXLR2027_DEMO"], let status = Fixture.load(path) {
            _store = State(initialValue: nil)
            _session = State(initialValue: AppSession(fixture: status))
        } else {
            let dryRun = environment["GOXLR2027_A_SEC"] != nil
            let store = GoXLRStore(endpoint: endpoint)
            let session = AppSession(store: store, dryRun: dryRun)
            // Le moteur : celui qui tourne déjà, sinon celui de l'app (jamais lancé en mode à sec).
            var configuration = EngineManager.Configuration()
            configuration.endpoint = endpoint
            configuration.launchAllowed = !dryRun
            let engine = EngineManager(configuration: configuration)
            // Le moteur se met au premier plan à son lancement : l'app reprend la main.
            engine.onEmbeddedReady = { NSApplication.shared.activate() }
            session.engine = engine
            AppDelegate.engine = engine
            Task { await engine.start() }
            _store = State(initialValue: store)
            _session = State(initialValue: session)
        }
        _router = State(initialValue: InterfaceRouter(endpoint: endpoint))
        if !Licences.complete {
            FileHandle.standardError.write(Data("[licences] textes du moteur introuvables : la feuille Licences est incomplète\n".utf8))
        }
        // Lancée par `swift run`, l'app n'a pas de bundle : on force l'icône du Dock et le premier plan.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        Window(AppName.full, id: "principale") {
            RootView(store: store, session: session, router: router)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandMenu("Interface") {
                ForEach(Array(InterfaceChoice.allCases.enumerated()), id: \.element) { index, choice in
                    Toggle(choice.title, isOn: Binding(get: { router.current == choice }, set: { if $0 { router.current = choice } }))
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
                Divider()
                Button(L("Classique (dans le navigateur)", "Classic (in the browser)")) { router.openClassic() }
                    .keyboardShortcut("3", modifiers: .command)
            }
        }

        MenuBarExtra(AppName.full, systemImage: "slider.vertical.3") {
            MenuBarContent(session: session)
        }
    }
}

/// Fermer la fenêtre ne quitte pas l'app (elle reste dans la barre des menus) ; quitter arrête le
/// moteur embarqué, si c'est l'app qui l'a lancé.
final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static var engine: EngineManager?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        Self.engine?.stop()
    }
}

/// Menu de la barre des menus : état de l'appareil, micro, fenêtre, quitter.
struct MenuBarContent: View {
    let session: AppSession

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(session.menuBarStatus)
        Button(session.micMuted ? L("Rouvrir le micro", "Unmute the mic") : L("Couper le micro", "Mute the mic")) { session.toggleMic() }
            .disabled(!session.isLive || session.micToggleUnavailableReason != nil)
        Divider()
        Button(L("Ouvrir la fenêtre", "Open the window")) {
            openWindow(id: "principale")
            NSApplication.shared.activate()
        }
        Divider()
        Button(L("Quitter \(AppName.full)", "Quit \(AppName.full)")) { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}

extension AppSession {
    /// Une ligne pour la barre des menus : l'appareil et son micro, ou ce qui manque.
    var menuBarStatus: String {
        switch phase {
        case .ready:
            let name = capabilities?.isMini == true ? "GoXLR Mini" : "GoXLR"
            return L("\(name) branchée · micro \(micMuted ? "coupé" : "ouvert")", "\(name) connected · mic \(micMuted ? "muted" : "open")")
        case .noDevice: return L("Aucune GoXLR branchée", "No GoXLR connected")
        case .starting: return L("Connexion au moteur…", "Connecting to the engine…")
        case .engineUnreachable: return L("Le moteur ne répond pas", "The engine isn’t responding")
        case .unreadable: return L("L’état de l’appareil ne se lit pas", "The device state can’t be read")
        case .stale: return L("Connexion au moteur perdue", "Connection to the engine lost")
        }
    }
}

/// Contenu de la fenêtre : l'interface choisie, branchée sur la session partagée.
struct RootView: View {
    let store: GoXLRStore?
    let session: AppSession
    let router: InterfaceRouter

    var body: some View {
        Group {
            switch router.current {
            case .miroir: MiroirView(session: session, router: router)
            case .studio: StudioView(session: session, router: router)
            }
        }
        .frame(minWidth: 1024, minHeight: 640)
        .task { store?.start() }
        .onChange(of: store?.connection) { _, connection in
            if let connection { session.connectionChanged(connection) }
        }
    }
}

/// État figé lu dans un fichier JSON (démonstration, captures, autotest).
enum Fixture {
    static func load(_ path: String) -> DaemonStatus? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return try? JSONDecoder().decode(DaemonStatus.self, from: data)
    }

    /// Le jeu d'essai du paquet, cherché depuis le dossier courant (`app/`).
    static var bundled: DaemonStatus? {
        let environment = ProcessInfo.processInfo.environment
        return load(environment["GOXLR2027_FIXTURE"] ?? "Tests/GoXLRKitTests/Fixtures/etat-mini.json")
    }
}
