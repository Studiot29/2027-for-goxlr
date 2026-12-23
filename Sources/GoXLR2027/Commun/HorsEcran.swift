import SwiftUI

// Ce qui change dans un rendu hors écran (captures) : pas de verre, pas de défilement, pas de dépôt.

private struct PlainGlassKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Vrai pendant un rendu hors écran : le verre est remplacé par un aplat translucide.
    var plainGlass: Bool {
        get { self[PlainGlassKey.self] }
        set { self[PlainGlassKey.self] = newValue }
    }
}

/// Liste qui défile à l'écran, et qui s'étale simplement dans un rendu hors écran.
struct ScrollingList<Content: View>: View {
    @Environment(\.plainGlass) private var offscreen
    @ViewBuilder let content: Content

    var body: some View {
        if offscreen {
            VStack(spacing: 0) { content }.frame(maxHeight: .infinity, alignment: .top).clipped()
        } else {
            ScrollView { VStack(spacing: 0) { content } }
        }
    }
}

/// Dépôt de fichiers ; absent d'un rendu hors écran, où il se dessine comme une vue manquante.
struct FileDrop: ViewModifier {
    @Environment(\.plainGlass) private var offscreen
    @Binding var targeted: Bool
    let onDrop: ([URL]) -> Void

    func body(content: Content) -> some View {
        if offscreen {
            content
        } else {
            content.dropDestination(for: URL.self) { urls, _ in
                onDrop(urls)
                return !urls.isEmpty
            } isTargeted: {
                targeted = $0
            }
        }
    }
}

/// Bouton sans décor qui s'assombrit quand on appuie.
struct PressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.72 : 1)
            .offset(y: configuration.isPressed ? 1 : 0)
    }
}
