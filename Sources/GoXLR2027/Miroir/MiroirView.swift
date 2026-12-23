import GoXLRKit
import SwiftUI

/// L'interface « Miroir » : la scène de la maquette (1280 × 800), mise à l'échelle de la fenêtre.
struct MiroirView: View {
    let session: AppSession
    let router: InterfaceRouter

    @State private var state = MiroirState()
    /// « auto », « clair » ou « sombre ».
    @AppStorage("apparence") private var appearance = "auto"
    @Environment(\.colorScheme) private var systemScheme

    var body: some View {
        let dark = appearance == "auto" ? systemScheme == .dark : appearance == "sombre"
        let palette = Palette(dark: dark, accentHex: MiroirScene.accentHex(session))
        GeometryReader { geo in
            let k = max(0.3, min(geo.size.width / MiroirScene.size.width, geo.size.height / MiroirScene.size.height))
            MiroirScene(session: session, state: state, router: router, sharpness: k) {
                appearance = dark ? "clair" : "sombre"
            }
            .scaleEffect(k, anchor: .top)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .background(palette.desk)
        .environment(\.palette, palette)
        .environment(\.colorScheme, dark ? .dark : .light)
        .ignoresSafeArea()
        .task { await session.pollMicLevel() }
    }
}

/// La scène à taille fixe. Tout ce qu'elle montre vient de `session` et de `state` : elle se rend
/// aussi hors écran (captures).
struct MiroirScene: View {
    static let size = CGSize(width: 1280, height: 800)

    let session: AppSession
    let state: MiroirState
    let router: InterfaceRouter
    var sharpness: Double = 1
    var flipTheme: () -> Void = {}

    @Environment(\.palette) private var p

    /// Couleur d'accent de l'appareil, qui teinte l'app.
    static func accentHex(_ session: AppSession) -> String {
        session.mixer?.lighting.simple[.accent]?.colourOne ?? "4000FF"
    }

    private var hasDevice: Bool {
        switch session.phase {
        case .ready, .stale: session.mixer != nil
        default: false
        }
    }

    private var staleMessage: String? {
        if case let .stale(message) = session.phase { return message }
        return nil
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(p.desk)
            Group {
                if hasDevice {
                    screens
                        .saturation(staleMessage == nil ? 1 : 0.15)
                        .opacity(staleMessage == nil ? 1 : 0.55)
                        .disabled(staleMessage != nil)
                } else {
                    StatusScreen(session: session, router: router)
                }
            }
            .frame(width: 1280, height: 744, alignment: .topLeading)
            .offset(y: 56)
            Toolbar(session: session, state: state, router: router, enabled: hasDevice && staleMessage == nil, flipTheme: flipTheme)
            if hasDevice, state.menuOpen { MenuPanel(session: session, state: state) }
            if let staleMessage { banner(staleMessage, colour: p.danger) }
            if let error = session.lastError, staleMessage == nil { banner(error, colour: p.danger, bottom: true) }
            if let sheet = state.sheet { SheetLayer(session: session, state: state, sheet: sheet) }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .foregroundStyle(p.txt)
        .font(.system(size: 13))
        .clipped()
    }

    private var screens: some View {
        let place = state.screen.devicePlace
        return ZStack(alignment: .topLeading) {
            DeviceView(session: session, state: state, sharpness: sharpness)
                .scaleEffect(place.scale, anchor: .topLeading)
                .offset(x: place.x, y: place.y)
                .animation(.timingCurve(0.3, 0.7, 0.2, 1, duration: 0.24), value: state.screen)
            Group {
                switch state.screen {
                case .mix: MixerScreen(session: session, state: state)
                case .mic: MicScreen(session: session, state: state)
                case .route: RouteScreen(session: session, state: state)
                case .light: LightScreen(session: session, state: state)
                case .prof: ProfilesScreen(session: session, state: state)
                case .set: SettingsScreen(session: session, state: state)
                }
            }
        }
        .frame(width: 1280, height: 744, alignment: .topLeading)
    }

    private func banner(_ message: String, colour: Color, bottom: Bool = false) -> some View {
        Text(message)
            .mText(13, .semibold)
            .foregroundStyle(Color.white)
            .lineLimit(2)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background { Capsule().fill(colour).shadow(color: .black.opacity(0.3), radius: 10, y: 4) }
            .frame(width: 1280, alignment: .center)
            .offset(y: bottom ? 740 : 64)
            .accessibilityAddTraits(.isStaticText)
            .allowsHitTesting(false)
    }
}

// MARK: - Barre d'outils

struct Toolbar: View {
    let session: AppSession
    let state: MiroirState
    let router: InterfaceRouter
    let enabled: Bool
    let flipTheme: () -> Void

    @Environment(\.palette) private var p
    @Environment(\.plainGlass) private var offscreen

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text(AppName.bar)
                .font(.system(size: 15, weight: .bold))
                .tracking(-0.15)
                .offset(x: 92, y: 18)
                .accessibilityLabel(AppName.full)
                .accessibilityAddTraits(.isHeader)
            Group {
                profilePill.offset(x: 266, y: 12)
                tabs.offset(x: 462, y: 8)
            }
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.45)
            cluster.offset(x: 1280 - 16 - 130, y: 8)
        }
        .frame(width: 1280, height: 56, alignment: .topLeading)
    }

    private var profilePill: some View {
        Button {
            state.go(.prof)
        } label: {
            HStack(spacing: 8) {
                Circle().fill(p.acc).frame(width: 8, height: 8).shadow(color: p.acc, radius: 4)
                Text(session.mixer?.profileName ?? L("Aucun profil", "No profile")).mText(12, .medium).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(width: 188, height: 32)
            .navGlass(Capsule())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(L("Changer de profil", "Switch profile"))
        .accessibilityValue(session.mixer?.profileName ?? "")
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(MiroirState.Screen.allCases) { screen in
                let on = state.screen == screen && enabled
                Button {
                    state.go(screen)
                } label: {
                    HStack(spacing: 6) {
                        Icon(d: screen.glyph, size: 15)
                        Text(screen.title).mText(12, .semibold)
                    }
                    .foregroundStyle(on ? p.accTxt : p.txt2)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background { Capsule().fill(on ? p.tabOn : .clear).shadow(color: .black.opacity(on ? 0.18 : 0), radius: 1.5, y: 1) }
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .frame(width: 600, height: 40)
        .navGlass(Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Écrans", "Screens"))
    }

    /// À droite : panneau rapide, choix de l'interface, apparence.
    private var cluster: some View {
        HStack(spacing: 2) {
            Button {
                state.menuOpen.toggle()
            } label: {
                Icon(d: Glyph.menuPanel, size: 18, lineWidth: 1.7)
                    .frame(width: 40, height: 34)
                    .background { Capsule().fill(state.menuOpen ? p.tabOn : .clear) }
            }
            .buttonStyle(PressStyle())
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.45)
            .help(L("Panneau rapide", "Quick panel"))
            .accessibilityLabel(L("Afficher le panneau rapide", "Show the quick panel"))

            interfaceMenu

            Button(action: flipTheme) {
                Icon(d: p.dark ? Glyph.sun : Glyph.moon, size: 18, lineWidth: 1.7).frame(width: 40, height: 34)
            }
            .buttonStyle(PressStyle())
            .help(p.dark ? L("Passer en apparence claire", "Switch to light appearance") : L("Passer en apparence sombre", "Switch to dark appearance"))
            .accessibilityLabel(p.dark ? L("Passer en apparence claire", "Switch to light appearance") : L("Passer en apparence sombre", "Switch to dark appearance"))
        }
        .padding(3)
        .frame(width: 130, height: 40)
        .navGlass(Capsule())
    }

    @ViewBuilder
    private var interfaceMenu: some View {
        let label = Icon(d: Glyph.interfaces, size: 18, lineWidth: 1.7).frame(width: 40, height: 34).contentShape(Rectangle())
        if offscreen {
            label
        } else {
            Menu {
                InterfaceMenuItems(router: router)
            } label: {
                label
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .frame(width: 40, height: 34)
            .help(L("Changer d’interface : Miroir, Studio, Classique", "Switch interface: Miroir, Studio, Classic"))
            .accessibilityLabel("Interface")
            .accessibilityValue(router.current.title)
        }
    }
}

// MARK: - États sans appareil

/// Ce que la scène montre quand il n'y a pas d'état à afficher.
struct StatusScreen: View {
    let session: AppSession
    let router: InterfaceRouter

    @Environment(\.palette) private var p

    private var content: (glyph: String, title: String, body: String, detail: String) {
        let address = "\(router.endpoint.host):\(router.endpoint.port)"
        switch session.phase {
        case let .engineUnreachable(reason):
            return (
                Glyph.broadcast, L("Le moteur ne répond pas", "The engine isn’t responding"),
                L("\(AppName.full) pilote l’appareil à travers le moteur GoXLR Utility, attendu sur \(address). Lancez-le : la connexion reprend toute seule, un essai toutes les deux secondes.", "\(AppName.full) controls the device through the GoXLR Utility engine, expected on \(address). Start it: the connection resumes on its own, with a retry every two seconds."),
                reason)
        case .noDevice:
            return (
                Glyph.lineIn, L("Aucune GoXLR branchée", "No GoXLR connected"),
                L("Le moteur tourne. Branchez la GoXLR Mini en USB : elle apparaîtra ici sans rien toucher.", "The engine is running. Plug in the GoXLR Mini over USB: it will show up here on its own."), "")
        case let .unreadable(detail):
            return (
                Glyph.settings, L("L’état de l’appareil ne se lit pas", "The device state can’t be read"),
                L("Le moteur répond, mais dans un format que cette version ne comprend pas. L’interface classique reste utilisable.", "The engine responds, but in a format this version doesn’t understand. The classic interface still works."),
                detail)
        default:
            return (Glyph.route, L("Connexion au moteur…", "Connecting to the engine…"), L("Recherche du moteur GoXLR Utility sur \(address).", "Looking for the GoXLR Utility engine on \(address)."), "")
        }
    }

    var body: some View {
        let content = content
        VStack(spacing: 14) {
            Icon(d: content.glyph, size: 44, lineWidth: 1.5).foregroundStyle(p.txt2)
            Text(content.title).font(.system(size: 28, weight: .bold)).tracking(-0.5)
            Text(content.body).mText(15).foregroundStyle(p.txt2).multilineTextAlignment(.center).frame(maxWidth: 560)
            if !content.detail.isEmpty {
                Text(content.detail).mText(12).foregroundStyle(p.txt2).multilineTextAlignment(.center).lineLimit(3).frame(maxWidth: 560)
            }
            Button {
                router.openClassic()
            } label: {
                Text(L("Ouvrir l’interface classique", "Open the classic interface"))
                    .mText(13, .semibold)
                    .padding(.horizontal, 20)
                    .frame(height: 44)
                    .background { Capsule().fill(p.card2) }
                    .overlay { Capsule().strokeBorder(p.line, lineWidth: 1) }
            }
            .buttonStyle(PressStyle())
            .padding(.top, 10)
        }
        .padding(40)
        .frame(width: 1280, height: 744)
        .accessibilityElement(children: .contain)
    }
}
