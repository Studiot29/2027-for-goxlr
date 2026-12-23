import GoXLRKit
import SwiftUI

/// Écran Éclairage : l'appareil dessiné (on clique ce qu'on veut colorer), puis les couleurs.
struct StudioLighting: View {
    let session: AppSession
    let state: StudioState

    @Environment(\.studio) private var p

    private var lighting: Lighting? { session.mixer?.lighting }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            stage
            VStack(spacing: 8) {
                selectionCard
                accentCard
                animationCard
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 1032, height: 728, alignment: .topLeading)
    }

    // MARK: Appareil

    private var accentHex: String { lighting?.simple[.accent]?.colourOne ?? "000000" }

    private var stage: some View {
        VStack(spacing: 14) {
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(FaderName.allCases, id: \.self) { fader in
                        deviceColumn(fader)
                    }
                    VStack(spacing: 12) {
                        Spacer(minLength: 0)
                        deviceButton(.bleep, "Bleep", height: 64)
                        deviceButton(.cough, "Cough", height: 64)
                    }
                    .frame(width: 84)
                }
            }
            .padding(22)
            .frame(width: 496, height: 628)
            .background { RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(hex: "17140F")) }
            .overlay {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Color(hex: accentHex), lineWidth: 2)
                    .shadow(color: Color(hex: accentHex, opacity: 0.7), radius: 8)
            }
            .shadow(color: .black.opacity(0.35), radius: 18, y: 12)
            SCaption(L("Cliquez sur un fader ou un bouton pour changer ses couleurs.", "Click a fader or a button to change its colors."))
        }
        .frame(width: 560, height: 728)
        .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(p.stage) }
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(p.cardRing, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Appareil", "Device"))
    }

    private func deviceColumn(_ fader: FaderName) -> some View {
        let channel = session.channel(of: fader)
        let light = lighting?.faders[fader]
        let on = state.lightSelection == .fader(fader)
        let fraction = session.percent(channel) / 100
        return VStack(spacing: 12) {
            Button {
                state.lightSelection = .fader(fader)
            } label: {
                VStack(spacing: 8) {
                    Text(channel.studioName).sFont(10, .semibold).foregroundStyle(Color(hex: "BBB1A2")).lineLimit(1)
                    FaderLightColumn(
                        style: light?.style ?? .twoColour, one: light?.colours.colourOne ?? "000000", two: light?.colours.colourTwo ?? "000000",
                        fraction: fraction)
                }
                .padding(.vertical, 10)
                .frame(width: 80)
                .frame(maxHeight: .infinity)
                .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(on ? 0.1 : 0.04)) }
                .overlay { selectionRing(on, radius: 14) }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(L("Couleurs du fader \(fader.letter), \(channel.studioName)", "Colors of fader \(fader.letter), \(channel.studioName)"))
            .accessibilityAddTraits(on ? .isSelected : [])
            deviceButton(fader.muteButton, "Mute", height: 52)
        }
        .frame(width: 80)
    }

    private func selectionRing(_ on: Bool, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(on ? Color.white : Color.white.opacity(0.08), lineWidth: on ? 2 : 1)
    }

    /// Vrai si le bouton est allumé sur l'appareil en ce moment.
    private func isLit(_ button: DeviceButton) -> Bool {
        switch button {
        case .cough: return session.mixer?.coughButton.state.isMuted ?? false
        case .bleep: return session.mixer?.buttonDown[.bleep] ?? false
        default:
            guard let fader = FaderName.allCases.first(where: { $0.muteButton == button }) else { return false }
            return session.muteState(of: fader).isMuted
        }
    }

    private func deviceButton(_ button: DeviceButton, _ title: String, height: CGFloat) -> some View {
        let light = lighting?.buttons[button]
        let one = RGB(hex: light?.colours.colourOne ?? "000000")
        let two = RGB(hex: light?.colours.colourTwo ?? "000000")
        let colour: Color = if isLit(button) {
            one.color(opacity: 1)
        } else {
            switch light?.offStyle ?? .dimmed {
            case .dimmed: one.color(opacity: 0.25)
            case .colour2: two.color(opacity: 1)
            case .dimmedColour2: two.color(opacity: 0.25)
            }
        }
        let on = state.lightSelection == .button(button)
        return Button {
            state.lightSelection = .button(button)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: "0C0A08"))
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colour)
                Text(title).sFont(11, .semibold).foregroundStyle(Color.white).shadow(color: .black.opacity(0.8), radius: 2)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay { selectionRing(on, radius: 12) }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(L("Couleurs du bouton \(Self.buttonName(button))", "Colors of the \(Self.buttonName(button)) button"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private static func buttonName(_ button: DeviceButton) -> String {
        switch button {
        case .bleep: "Bleep"
        case .cough: "Cough"
        default: "mute " + (FaderName.allCases.first { $0.muteButton == button }?.letter ?? "")
        }
    }

    // MARK: Élément choisi

    private var selectionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch state.lightSelection {
            case let .fader(fader): faderControls(fader)
            case let .button(button): buttonControls(button)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Couleurs de l’élément choisi", "Colors of the selected element"))
    }

    @ViewBuilder
    private func faderControls(_ fader: FaderName) -> some View {
        let light = lighting?.faders[fader]
        let one = light?.colours.colourOne ?? "000000"
        let two = light?.colours.colourTwo ?? "000000"
        let styles: [(FaderDisplayStyle, String)] = [
            (.twoColour, L("Deux couleurs", "Two colors")), (.gradient, L("Dégradé", "Gradient")), (.meter, L("Vumètre", "Meter")), (.gradientMeter, L("Dégradé vumètre", "Gradient meter")),
        ]
        STitle("Fader \(fader.letter) · \(session.channel(of: fader).studioName)", size: 15)
        SCaption("Style")
        VStack(spacing: 2) {
            ForEach([0, 2], id: \.self) { start in
                HStack(spacing: 2) {
                    ForEach(styles[start..<start + 2], id: \.0) { item in
                        SSeg(label: item.1, on: light?.style == item.0, height: 36) {
                            session.perform(.setFaderDisplayStyle(fader, item.0))
                        }
                    }
                }
            }
        }
        .padding(2)
        .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.well) }
        HStack(spacing: 8) {
            ColourField(label: L("Couleur 1", "Color 1"), hex: one) { session.throttled("light.f1.\(fader.rawValue)", .setFaderColours(fader, $0, two)) }
            ColourField(label: L("Couleur 2", "Color 2"), hex: two) { session.throttled("light.f2.\(fader.rawValue)", .setFaderColours(fader, one, $0)) }
        }
        SoftButton(title: L("Appliquer aux 4 faders", "Apply to all 4 faders"), height: 40, expand: true) {
            session.applyFaderLightToAll(from: fader)
            if session.isLive { state.say(L("Couleurs appliquées aux 4 faders", "Colors applied to all 4 faders")) }
        }
    }

    @ViewBuilder
    private func buttonControls(_ button: DeviceButton) -> some View {
        let light = lighting?.buttons[button]
        let one = light?.colours.colourOne ?? "000000"
        let two = light?.colours.colourTwo ?? "000000"
        let count = session.capabilities?.buttons.count ?? 6
        STitle(L("Bouton ", "Button: ") + Self.buttonName(button), size: 15)
        HStack(spacing: 8) {
            ColourField(label: L("Couleur allumée", "On color"), hex: one) { session.throttled("light.b1.\(button.rawValue)", .setButtonColours(button, $0, two)) }
            ColourField(label: L("Couleur éteinte", "Off color"), hex: two) { session.throttled("light.b2.\(button.rawValue)", .setButtonColours(button, one, $0)) }
        }
        SCaption(L("Quand le bouton est éteint", "When the button is off"))
        SSegments {
            SSeg(label: L("Atténué", "Dimmed"), on: light?.offStyle == .dimmed, height: 36, fontSize: 11) { session.perform(.setButtonOffStyle(button, .dimmed)) }
            SSeg(label: L("Couleur 2", "Color 2"), on: light?.offStyle == .colour2, height: 36, fontSize: 11) { session.perform(.setButtonOffStyle(button, .colour2)) }
            SSeg(label: L("Couleur 2 atténuée", "Dimmed color 2"), on: light?.offStyle == .dimmedColour2, height: 36, fontSize: 11) {
                session.perform(.setButtonOffStyle(button, .dimmedColour2))
            }
        }
        SoftButton(title: L("Appliquer aux \(count) boutons", "Apply to all \(count) buttons"), height: 40, expand: true) {
            session.applyButtonLightToAll(from: button)
            if session.isLive { state.say(L("Couleurs appliquées aux \(count) boutons", "Colors applied to all \(count) buttons")) }
        }
    }

    // MARK: Accent

    private var accentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            STitle(L("Couleur d’accent", "Accent color"))
            HStack(spacing: 8) {
                ColourField(label: L("Voyant d’accent", "Accent light"), hex: accentHex) { session.throttled("light.accent", .setSimpleColour(.accent, $0)) }
                SoftButton(title: L("Appliquer à tout l’appareil", "Apply to the whole device"), height: 52) {
                    session.applyAccentToAll()
                    if session.isLive { state.say(L("Accent appliqué à tout l’appareil", "Accent applied to the whole device")) }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .sCard(p)
    }

    // MARK: Animation

    private var animationCard: some View {
        let animation = lighting?.animation
        let mode = animation?.mode ?? .noAnimation
        let noMod = mode == .noAnimation
        let noDirection = noMod || mode == .retroRainbow
        let mod1 = session.level("anim.1", animation?.mod1 ?? 0)
        let mod2 = session.level("anim.2", animation?.mod2 ?? 0)
        let direction = animation?.waterfallDirection ?? .down
        let modes: [(AnimationMode, String)] = [
            (.noAnimation, L("Aucune", "None")), (.retroRainbow, L("Arc-en-ciel rétro", "Retro rainbow")), (.rainbowDark, L("Arc-en-ciel sombre", "Dark rainbow")),
            (.rainbowBright, L("Arc-en-ciel vif", "Bright rainbow")), (.simple, "Simple"), (.ripple, L("Ondulation", "Ripple")),
        ]
        return VStack(alignment: .leading, spacing: 8) {
            STitle("Animation")
            VStack(spacing: 4) {
                ForEach([0, 3], id: \.self) { start in
                    HStack(spacing: 4) {
                        ForEach(modes[start..<start + 3], id: \.0) { item in
                            animationButton(item.0, item.1, on: mode == item.0)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                SParam(label: "Mod 1", accessibilityLabel: L("Animation, réglage 1", "Animation, setting 1"), text: "\(Int(mod1))", value: mod1, range: 0...100) {
                    session.drag("anim.1", $0, .setAnimationMod1(UInt8($0)))
                }
                SParam(label: "Mod 2", accessibilityLabel: L("Animation, réglage 2", "Animation, setting 2"), text: "\(Int(mod2))", value: mod2, range: 0...100) {
                    session.drag("anim.2", $0, .setAnimationMod2(UInt8($0)))
                }
            }
            .disabled(noMod)
            .opacity(noMod ? 0.4 : 1)
            HStack(spacing: 8) {
                SCaption(L("Cascade", "Waterfall")).frame(width: 52, alignment: .leading)
                SSegments {
                    SSeg(label: L("Bas", "Down"), on: direction == .down, height: 30) { session.perform(.setAnimationWaterfall(.down)) }
                    SSeg(label: L("Haut", "Up"), on: direction == .up, height: 30) { session.perform(.setAnimationWaterfall(.up)) }
                    SSeg(label: L("Arrêt", "Off"), on: direction == .off, height: 30) { session.perform(.setAnimationWaterfall(.off)) }
                }
            }
            .disabled(noDirection)
            .opacity(noDirection ? 0.4 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .sCard(p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Animation")
    }

    private func animationButton(_ mode: AnimationMode, _ label: String, on: Bool) -> some View {
        let reason = session.reason(for: .setAnimationMode(mode))
        return Button {
            session.perform(.setAnimationMode(mode))
        } label: {
            Text(label)
                .sFont(11, on ? .semibold : .regular)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(on ? p.onAccent : p.ink)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? p.accent : p.raised) }
        }
        .buttonStyle(PressStyle())
        .disabled(reason != nil)
        .opacity(reason == nil ? 1 : 0.4)
        .help(reason ?? "")
        .accessibilityLabel(reason.map { L("\(label), indisponible : \($0)", "\(label), unavailable: \($0)") } ?? label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// La colonne lumineuse d'un fader, selon son style.
/// Couleur 1 = au-dessus du capuchon, couleur 2 = dessous (comme sur l'appareil).
struct FaderLightColumn: View {
    let style: FaderDisplayStyle
    let one: String
    let two: String
    /// Position du fader, de 0 à 1.
    let fraction: Double

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height
            let level = max(0, min(1, fraction))
            let top = Color(hex: one), bottom = Color(hex: two)
            let gradient = LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 6).fill(Color(hex: "0C0A08")).frame(width: 14)
                VStack(spacing: 0) {
                    switch style {
                    case .twoColour:
                        Rectangle().fill(top).frame(height: height * (1 - level))
                        Rectangle().fill(bottom)
                    case .gradient:
                        Rectangle().fill(gradient)
                    case .meter:
                        Spacer(minLength: 0)
                        Rectangle().fill(bottom).frame(height: height * level)
                    case .gradientMeter:
                        Spacer(minLength: 0)
                        Rectangle().fill(gradient).frame(height: height * level)
                    }
                }
                .frame(width: 14, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                RoundedRectangle(cornerRadius: 5)
                    .fill(LinearGradient(colors: [Color(hex: "6A6156"), Color(hex: "37312B")], startPoint: .top, endPoint: .bottom))
                    .frame(width: 44, height: 24)
                    .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
                    .offset(y: (height - 24) * (1 - level))
            }
            .frame(width: geo.size.width, height: height, alignment: .top)
        }
        .frame(width: 48)
        .accessibilityHidden(true)
    }
}
