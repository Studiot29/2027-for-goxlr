import GoXLRKit
import SwiftUI

/// L'interface « Studio » : la scène de la maquette (1280 × 800), mise à l'échelle de la fenêtre.
struct StudioView: View {
    let session: AppSession
    let router: InterfaceRouter

    @State private var state = StudioState()
    /// « auto », « clair » ou « sombre » (réglage partagé avec Miroir).
    @AppStorage("apparence") private var appearance = "auto"
    @Environment(\.colorScheme) private var systemScheme

    var body: some View {
        let dark = appearance == "auto" ? systemScheme == .dark : appearance == "sombre"
        let palette = StudioPalette(dark: dark)
        GeometryReader { geo in
            let k = max(0.3, min(geo.size.width / StudioScene.size.width, geo.size.height / StudioScene.size.height))
            StudioScene(session: session, state: state, router: router, appearance: appearance) { appearance = $0 }
                .scaleEffect(k, anchor: .top)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .background(palette.bg)
        .environment(\.studio, palette)
        .environment(\.colorScheme, dark ? .dark : .light)
        .ignoresSafeArea()
        .task { await session.pollMicLevel() }
    }
}

/// La scène à taille fixe. Tout ce qu'elle montre vient de `session` et de `state` : elle se rend
/// aussi hors écran (captures).
struct StudioScene: View {
    static let size = CGSize(width: 1280, height: 800)
    /// Repère dans lequel les menus se placent.
    nonisolated static let space = "studio"

    let session: AppSession
    let state: StudioState
    let router: InterfaceRouter
    var appearance = "auto"
    var setAppearance: (String) -> Void = { _ in }

    @Environment(\.studio) private var p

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

    private var live: Bool { hasDevice && staleMessage == nil }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(p.bg)
            if hasDevice { glows.opacity(staleMessage == nil ? 1 : 0.3) }
            HStack(alignment: .top, spacing: 0) {
                Sidebar(session: session, state: state, enabled: live)
                    .padding(.leading, 8)
                    .padding(.vertical, 8)
                VStack(spacing: 0) {
                    StudioToolbar(session: session, state: state, router: router, enabled: live, hasDevice: hasDevice, appearance: appearance, setAppearance: setAppearance)
                    content.frame(width: 1032, height: 728, alignment: .topLeading)
                }
                .padding(.horizontal, 16)
                .frame(width: 1064, height: 800, alignment: .top)
            }
            if live, state.panel { QuickPanel(session: session, state: state) }
            if state.sheet { LicenceSheet(state: state) }
            if live, let menu = state.menu { MenuLayer(session: session, state: state, request: menu) }
            if let staleMessage { notice(staleMessage, top: false) }
            if let error = session.lastError, staleMessage == nil {
                notice(error, top: false)
            } else if !state.toast.isEmpty {
                toast(state.toast)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .coordinateSpace(.named(Self.space))
        .foregroundStyle(p.ink)
        .font(.system(size: 13))
        .clipped()
        .onExitCommand { state.closeOverlays() }
    }

    @ViewBuilder
    private var content: some View {
        if hasDevice {
            Group {
                switch state.screen {
                case .mix: StudioMixer(session: session, state: state)
                case .mic: StudioMic(session: session, state: state)
                case .route: StudioRouting(session: session, state: state)
                case .light: StudioLighting(session: session, state: state)
                case .prof: StudioProfiles(session: session, state: state)
                case .set: StudioSettings(session: session, state: state, router: router)
                }
            }
            .saturation(staleMessage == nil ? 1 : 0.15)
            .opacity(staleMessage == nil ? 1 : 0.55)
            .disabled(staleMessage != nil)
        } else {
            StudioStatus(session: session, router: router)
        }
    }

    /// Halos sous le verre de la barre latérale : les quatre voies des faders.
    private var glows: some View {
        let spots: [(x: Double, y: Double, w: Double, h: Double)] = [(-40, 30, 220, 190), (60, 220, 200, 190), (-50, 410, 220, 190), (50, 600, 200, 190)]
        return ZStack(alignment: .topLeading) {
            ForEach(Array(FaderName.allCases.enumerated()), id: \.offset) { index, fader in
                let channel = session.channel(of: fader)
                let strength = session.muteState(of: fader).isMuted ? 0.04 : 0.08 + session.percent(channel) / 100 * 0.3
                let spot = spots[index]
                Ellipse()
                    .fill(EllipticalGradient(
                        colors: [channel.studioColour.opacity(strength * 1.5), channel.studioColour.opacity(strength * 0.6), channel.studioColour.opacity(0)],
                        center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
                    .frame(width: spot.w + 140, height: spot.h + 140)
                    .offset(x: spot.x - 70, y: spot.y - 70)
            }
        }
        .frame(width: 320, height: 800, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func toast(_ message: String) -> some View {
        Text(message)
            .sFont(12, .semibold)
            .foregroundStyle(p.bg)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background { Capsule().fill(p.ink).shadow(color: .black.opacity(0.3), radius: 12, y: 8) }
            .frame(width: 1064, alignment: .center)
            .offset(x: 216, y: 740)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.updatesFrequently)
    }

    /// Bandeau rouge : coupure (en haut) ou refus d'une action (en bas).
    private func notice(_ message: String, top: Bool) -> some View {
        Text(message)
            .sFont(12, .semibold)
            .foregroundStyle(Color.white)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background { Capsule().fill(p.danger).shadow(color: .black.opacity(0.3), radius: 12, y: 8) }
            .frame(width: 1064, alignment: .center)
            .offset(x: 216, y: top ? 62 : 740)
            .allowsHitTesting(false)
            .accessibilityAddTraits(.isStaticText)
    }
}

// MARK: - Barre latérale

struct Sidebar: View {
    let session: AppSession
    let state: StudioState
    let enabled: Bool

    @Environment(\.studio) private var p
    @Environment(\.plainGlass) private var offscreen

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            trafficLights.padding(.horizontal, 6).padding(.bottom, 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(AppName.short).font(.system(size: 22, weight: .bold)).tracking(-0.44)
                SCaption(AppName.caption)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AppName.full)
            .accessibilityAddTraits(.isHeader)
            VStack(spacing: 2) {
                ForEach(StudioState.Screen.allCases) { screen in
                    navButton(screen)
                }
            }
            .disabled(!enabled)
            .opacity(enabled ? 1 : 0.45)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Sections")
            Spacer(minLength: 0)
            deviceStatus
        }
        .padding(EdgeInsets(top: 14, leading: 10, bottom: 10, trailing: 10))
        .frame(width: 208, height: 784, alignment: .topLeading)
        .sGlass(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// La place des trois boutons de la fenêtre. À l'écran ce sont ceux du système ; dans un rendu
    /// hors écran on les dessine, comme sur la maquette.
    private var trafficLights: some View {
        HStack(spacing: 8) {
            ForEach(["FF5F57", "FEBC2E", "28C840"], id: \.self) { hex in
                Circle().fill(Color(hex: hex)).frame(width: 12, height: 12)
            }
        }
        .opacity(offscreen ? 1 : 0)
        .accessibilityHidden(true)
    }

    private func navButton(_ screen: StudioState.Screen) -> some View {
        let on = state.screen == screen && enabled
        return Button {
            state.go(screen)
        } label: {
            HStack(spacing: 12) {
                SIcon(screen.glyph, 18).foregroundStyle(on ? p.accent : p.ink2)
                Text(screen.title).sFont(13, on ? .semibold : .regular).foregroundStyle(on ? p.ink : p.ink2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background {
                if on {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.segOn).shadow(color: .black.opacity(0.14), radius: 2, y: 1)
                }
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var deviceStatus: some View {
        let model = switch session.mixer?.hardware.deviceType {
        case .mini: "GoXLR Mini"
        case .full: "GoXLR"
        default: L("Appareil", "Device")
        }
        let (title, detail, colour): (String, String, Color) = switch session.phase {
        case .ready: (model, L("Connectée en USB", "Connected over USB"), p.ok)
        case .stale: (model, L("Dernier état connu", "Last known state"), p.danger)
        case .noDevice: (L("Aucun appareil", "No device"), L("Moteur prêt", "Engine ready"), p.ink3)
        case .engineUnreachable: (L("Moteur injoignable", "Engine unreachable"), L("Nouvel essai en cours…", "Retrying…"), p.danger)
        case .unreadable: (L("État illisible", "Unreadable state"), L("Le moteur répond", "The engine responds"), p.danger)
        case .starting: (L("Connexion…", "Connecting…"), L("Recherche du moteur", "Looking for the engine"), p.ink3)
        }
        return HStack(spacing: 10) {
            Circle().fill(colour).frame(width: 8, height: 8).shadow(color: colour, radius: 4)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).sFont(12, .semibold).lineLimit(1)
                SCaption(detail)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(p.well) }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Barre d'outils

struct StudioToolbar: View {
    let session: AppSession
    let state: StudioState
    let router: InterfaceRouter
    let enabled: Bool
    /// Faux : aucun état d'appareil à montrer, les profils et le micro disparaissent.
    let hasDevice: Bool
    let appearance: String
    let setAppearance: (String) -> Void

    @Environment(\.studio) private var p
    @Environment(\.plainGlass) private var offscreen

    var body: some View {
        HStack(spacing: 8) {
            Text(hasDevice ? state.screen.title : AppName.full)
                .font(.system(size: 20, weight: .bold)).tracking(-0.3)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if hasDevice {
                Group {
                    profilePill(L("Profil", "Profile"), session.mixer?.profileName ?? L("Aucun", "None"), .profile, 170)
                    profilePill(L("Profil micro", "Mic profile"), session.mixer?.micProfileName ?? L("Aucun", "None"), .micProfile, 110)
                    micPill
                }
                .disabled(!enabled)
                .opacity(enabled ? 1 : 0.45)
            }
            themeGroup
            interfaceMenu
            if hasDevice {
                panelButton
                    .disabled(!enabled)
                    .opacity(enabled ? 1 : 0.45)
            }
        }
        .frame(width: 1032, height: 56)
    }

    private func profilePill(_ title: String, _ name: String, _ kind: StudioState.MenuKind, _ maxName: CGFloat) -> some View {
        MenuAnchor(state: state, kind: kind, label: title, value: name) {
            HStack(spacing: 8) {
                SCaption(title).fixedSize()
                Text(name).sFont(12, .semibold).lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: maxName, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                SIcon(SGlyph.chevron, 14)
            }
            .padding(.leading, 14)
            .padding(.trailing, 12)
            .frame(height: 36)
            .sGlass(Capsule())
        }
    }

    private var micPill: some View {
        let muted = session.micMuted
        let reason = session.micToggleUnavailableReason
        return Button {
            session.toggleMic()
        } label: {
            HStack(spacing: 8) {
                SIcon(muted ? SGlyph.micOff : SGlyph.mic, 15)
                Text(muted ? L("Micro coupé", "Mic muted") : L("Micro ouvert", "Mic open")).sFont(12, .semibold)
            }
            .foregroundStyle(muted ? Color.white : p.ink)
            .frame(width: 136, height: 36)
            .modifier(MicPillBackground(muted: muted))
        }
        .buttonStyle(PressStyle())
        .disabled(reason != nil)
        .opacity(reason == nil ? 1 : 0.45)
        .help(reason ?? (muted ? L("Rétablir le micro", "Unmute the mic") : L("Couper le micro partout", "Mute the mic everywhere")))
        .accessibilityLabel(muted ? L("Rétablir le micro", "Unmute the mic") : L("Couper le micro", "Mute the mic"))
        .accessibilityValue(muted ? L("coupé", "muted") : L("ouvert", "open"))
        .accessibilityHint(reason ?? "")
    }

    private var themeGroup: some View {
        HStack(spacing: 2) {
            themeButton("auto", L("Apparence du système", "System appearance")) { AutoThemeIcon(size: 15) }
            themeButton("clair", L("Apparence claire", "Light appearance")) { SIcon(SGlyph.sun, 15) }
            themeButton("sombre", L("Apparence sombre", "Dark appearance")) { SIcon(SGlyph.moon, 15) }
        }
        .padding(2)
        .sGlass(Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Apparence", "Appearance"))
    }

    private func themeButton<Glyph: View>(_ value: String, _ label: String, @ViewBuilder glyph: () -> Glyph) -> some View {
        let on = appearance == value
        return Button {
            setAppearance(value)
        } label: {
            glyph()
                .foregroundStyle(on ? p.ink : p.ink2)
                .frame(width: 34, height: 32)
                .background {
                    if on { Capsule().fill(p.segOn).shadow(color: .black.opacity(0.22), radius: 1.5, y: 1) }
                }
        }
        .buttonStyle(PressStyle())
        .help(label)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Même menu que dans la barre de Miroir : Miroir, Studio, Classique. Toujours actif,
    /// pour pouvoir changer d'interface même sans appareil.
    @ViewBuilder
    private var interfaceMenu: some View {
        let label = SIcon(Glyph.interfaces, 17).frame(width: 36, height: 36).sGlass(Circle()).contentShape(Circle())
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
            .frame(width: 36, height: 36)
            .help(L("Changer d’interface : Miroir, Studio, Classique", "Switch interface: Miroir, Studio, Classic"))
            .accessibilityLabel("Interface")
            .accessibilityValue(router.current.title)
        }
    }

    private var panelButton: some View {
        Button {
            state.menu = nil
            state.panel.toggle()
        } label: {
            SIcon(SGlyph.panel, 17).frame(width: 36, height: 36).sGlass(Circle())
        }
        .buttonStyle(PressStyle())
        .help(L("Panneau rapide", "Quick panel"))
        .accessibilityLabel(L("Afficher le panneau rapide", "Show the quick panel"))
    }
}

/// Fond du bouton « Micro ouvert / coupé » : verre, ou rouge quand le micro est coupé.
private struct MicPillBackground: ViewModifier {
    @Environment(\.studio) private var p
    let muted: Bool

    func body(content: Content) -> some View {
        if muted {
            content
                .background { Capsule().fill(p.danger) }
                .overlay { Capsule().strokeBorder(p.glassLine, lineWidth: 1) }
        } else {
            content.sGlass(Capsule())
        }
    }
}

// MARK: - États sans appareil

/// Ce que Studio montre quand il n'y a pas d'état à afficher.
struct StudioStatus: View {
    let session: AppSession
    let router: InterfaceRouter

    @Environment(\.studio) private var p

    private var content: (glyph: String, title: String, body: String, detail: String) {
        let address = "\(router.endpoint.host):\(router.endpoint.port)"
        switch session.phase {
        case let .engineUnreachable(reason):
            return (
                SGlyph.broadcast, L("Le moteur ne répond pas", "The engine isn’t responding"),
                L("\(AppName.full) pilote l’appareil à travers le moteur GoXLR Utility, attendu sur \(address). Lancez-le : la connexion reprend toute seule, un essai toutes les deux secondes.", "\(AppName.full) controls the device through the GoXLR Utility engine, expected on \(address). Start it: the connection resumes on its own, with a retry every two seconds."),
                reason)
        case .noDevice:
            return (
                SGlyph.plug, L("Aucune GoXLR branchée", "No GoXLR connected"),
                L("Le moteur tourne. Branchez la GoXLR Mini en USB : elle apparaîtra ici sans rien toucher.", "The engine is running. Plug in the GoXLR Mini over USB: it will show up here on its own."), "")
        case let .unreadable(detail):
            return (
                SGlyph.settings, L("L’état de l’appareil ne se lit pas", "The device state can’t be read"),
                L("Le moteur répond, mais dans un format que cette version ne comprend pas. L’interface classique reste utilisable.", "The engine responds, but in a format this version doesn’t understand. The classic interface still works."),
                detail)
        default:
            return (SGlyph.route, L("Connexion au moteur…", "Connecting to the engine…"), L("Recherche du moteur GoXLR Utility sur \(address).", "Looking for the GoXLR Utility engine on \(address)."), "")
        }
    }

    var body: some View {
        let content = content
        VStack(spacing: 12) {
            SIcon(content.glyph, 40).foregroundStyle(p.ink2)
            Text(content.title).font(.system(size: 24, weight: .bold)).tracking(-0.4)
            Text(content.body).sFont(14).foregroundStyle(p.ink2).multilineTextAlignment(.center).frame(maxWidth: 520)
            if !content.detail.isEmpty {
                Text(content.detail).sFont(12).foregroundStyle(p.ink3).multilineTextAlignment(.center).lineLimit(3).frame(maxWidth: 520)
            }
            HStack(spacing: 8) {
                SoftButton(title: L("Ouvrir l’interface classique", "Open the classic interface"), height: 40, radius: 20, padding: 18) { router.openClassic() }
                SoftButton(title: L("Passer à l’interface Miroir", "Switch to the Miroir interface"), height: 40, radius: 20, padding: 18) { router.current = .miroir }
            }
            .padding(.top, 10)
        }
        .padding(40)
        .frame(width: 1032, height: 728)
        .sCard(p)
        .accessibilityElement(children: .contain)
    }
}
