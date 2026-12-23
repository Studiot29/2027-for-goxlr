import AppKit
import GoXLRKit
import Observation
import SwiftUI

/// Les interfaces de l'app. « Classique » n'est pas un écran : c'est l'interface web du moteur,
/// ouverte dans le navigateur par défaut.
enum InterfaceChoice: String, CaseIterable, Identifiable {
    case miroir
    case studio

    var id: String { rawValue }

    var title: String {
        switch self {
        case .miroir: "Miroir"
        case .studio: "Studio"
        }
    }
}

/// Choix de l'interface, partagé par toute l'app (menu « Interface » et bouton de la barre).
@MainActor
@Observable
final class InterfaceRouter {
    private static let key = "interface"

    var current: InterfaceChoice {
        didSet { UserDefaults.standard.set(current.rawValue, forKey: Self.key) }
    }

    let endpoint: DaemonEndpoint

    init(endpoint: DaemonEndpoint) {
        self.endpoint = endpoint
        current = UserDefaults.standard.string(forKey: Self.key).flatMap(InterfaceChoice.init(rawValue:)) ?? .miroir
    }

    /// Adresse de l'interface web du moteur.
    var classicURL: URL { URL(string: "http://\(endpoint.host):\(endpoint.port)/")! }

    func openClassic() {
        NSWorkspace.shared.open(classicURL)
    }
}

/// Les trois choix, à poser dans un `Menu` ou dans la barre de menus.
struct InterfaceMenuItems: View {
    let router: InterfaceRouter

    var body: some View {
        ForEach(InterfaceChoice.allCases) { choice in
            Button {
                router.current = choice
            } label: {
                if router.current == choice {
                    Label(choice.title, systemImage: "checkmark")
                } else {
                    Text(choice.title)
                }
            }
        }
        Divider()
        Button(L("Classique (dans le navigateur)", "Classic (in the browser)")) { router.openClassic() }
    }
}
