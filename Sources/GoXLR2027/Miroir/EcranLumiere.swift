import AppKit
import GoXLRKit
import SwiftUI

struct LightScreen: View {
    let session: AppSession
    let state: MiroirState

    @Environment(\.palette) private var p

    private static var swatches: [(hex: String, name: String)] { [
        ("000000", L("Éteint", "Off")), ("4000FF", L("Violet", "Purple")), ("00FF08", L("Vert", "Green")), ("00FFFF", "Cyan"), ("0A84FF", L("Bleu", "Blue")),
        ("FF00C8", "Magenta"), ("FF0000", L("Rouge", "Red")), ("FF9F0A", "Orange"), ("FFD60A", L("Jaune", "Yellow")), ("FFFFFF", L("Blanc", "White")),
    ] }

    var body: some View {
        ZStack(alignment: .topLeading) {
            animationCard
            inspector
        }
        .frame(width: 1280, height: 744, alignment: .topLeading)
    }

    private var lighting: Lighting? { session.mixer?.lighting }

    // MARK: Animation

    private var animationCard: some View {
        let animation = lighting?.animation
        let mode = animation?.mode ?? .noAnimation
        let unsupported = session.reason(for: .setAnimationMode(.simple))
        let noMod = mode == .noAnimation || unsupported != nil
        let noDirection = noMod || mode == .retroRainbow
        let mod1 = session.level("anim.1", animation?.mod1 ?? 0)
        let mod2 = session.level("anim.2", animation?.mod2 ?? 0)
        let direction = animation?.waterfallDirection ?? .down
        let modes: [(AnimationMode, String)] = [
            (.noAnimation, L("Aucune", "None")), (.retroRainbow, L("Arc-en-ciel rétro", "Retro rainbow")), (.rainbowDark, L("Arc-en-ciel sombre", "Dark rainbow")),
            (.rainbowBright, L("Arc-en-ciel vif", "Bright rainbow")), (.simple, "Simple"),
        ]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("Animation").mText(15, .semibold).padding(.trailing, 10)
                ForEach(modes, id: \.0) { item in
                    let reason = session.reason(for: .setAnimationMode(item.0))
                    Chip(label: item.1, on: mode == item.0, disabled: reason != nil, tip: reason ?? "") {
                        session.perform(.setAnimationMode(item.0))
                    }
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 20) {
                modSlider("Mod 1", mod1) { session.drag("anim.1", $0, .setAnimationMod1(UInt8($0))) }
                    .opacity(noMod ? 0.4 : 1).disabled(noMod)
                modSlider("Mod 2", mod2) { session.drag("anim.2", $0, .setAnimationMod2(UInt8($0))) }
                    .opacity(noMod ? 0.4 : 1).disabled(noMod)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    SectionLabel(L("Cascade", "Waterfall")).padding(.trailing, 4)
                    Chip(label: L("Bas", "Down"), on: direction == .down, disabled: noDirection) { session.perform(.setAnimationWaterfall(.down)) }
                    Chip(label: L("Haut", "Up"), on: direction == .up, disabled: noDirection) { session.perform(.setAnimationWaterfall(.up)) }
                    Chip(label: L("Arrêt", "Off"), on: direction == .off, disabled: noDirection) { session.perform(.setAnimationWaterfall(.off)) }
                }
            }
        }
        .panel(16, 604, 840, 124, padding: EdgeInsets(16), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Animation")
    }

    private func modSlider(_ label: String, _ value: Double, _ set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 8) {
            SectionLabel(label).fixedSize()
            MSlider(label: label, value: value, range: 0...100, valueText: "\(Int(value))", onChange: set).frame(width: 180)
            Text("\(Int(value))").mText(13).frame(width: 28, alignment: .leading)
        }
    }

    // MARK: Inspecteur

    private var title: (sub: String, title: String) {
        switch state.lightSelection {
        case let .fader(f): (session.channel(of: f).label, "Fader \(f.letter)")
        case let .mute(f): (session.channel(of: f).label, L("Bouton mute \(f.letter)", "Mute button \(f.letter)"))
        case .cough: (L("Colonne de droite", "Right column"), L("Bouton cough", "Cough button"))
        case .bleep: (L("Colonne de droite", "Right column"), L("Bouton bleep", "Bleep button"))
        case .accent: (L("Liseré de l’appareil et teinte de l’app", "Device trim and app tint"), L("Couleur d’accent", "Accent color"))
        }
    }

    /// Bouton de l'appareil choisi, s'il s'agit d'un bouton.
    private var selectedButton: DeviceButton? {
        switch state.lightSelection {
        case let .mute(f): f.muteButton
        case .cough: .cough
        case .bleep: .bleep
        default: nil
        }
    }

    private var inspector: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 0) {
                SectionLabel(title.sub)
                Text(title.title).font(.system(size: 28, weight: .bold)).tracking(-0.5)
            }
            switch state.lightSelection {
            case let .fader(fader): faderControls(fader)
            case .accent: accentControls
            default:
                if let button = selectedButton { buttonControls(button) }
            }
            Spacer(minLength: 0)
            WideButton(title: applyLabel) { applyToAll() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .panel(872, 16, 392, 712, padding: EdgeInsets(24), palette: p)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("Couleurs de l’élément choisi", "Colors of the selected element"))
    }

    private var applyLabel: String {
        switch state.lightSelection {
        case .fader: L("Appliquer aux 4 faders", "Apply to all 4 faders")
        case .accent: L("Appliquer à tout l’appareil", "Apply to the whole device")
        default: L("Appliquer aux \(session.capabilities?.buttons.count ?? 6) boutons", "Apply to all \(session.capabilities?.buttons.count ?? 6) buttons")
        }
    }

    private func applyToAll() {
        switch state.lightSelection {
        case let .fader(fader): session.applyFaderLightToAll(from: fader)
        case .accent: session.applyAccentToAll()
        default:
            if let button = selectedButton { session.applyButtonLightToAll(from: button) }
        }
    }

    @ViewBuilder
    private func faderControls(_ fader: FaderName) -> some View {
        let light = lighting?.faders[fader]
        let one = light?.colours.colourOne ?? "000000"
        let two = light?.colours.colourTwo ?? "000000"
        let styles: [(FaderDisplayStyle, String)] = [
            (.twoColour, L("Deux couleurs", "Two colors")), (.gradient, L("Dégradé", "Gradient")), (.meter, L("Vumètre", "Meter")), (.gradientMeter, L("Vumètre dégradé", "Gradient meter")),
        ]
        LabelledBlock(label: "Style") {
            EqualGrid(items: styles, columns: 2) { item in
                Chip(label: item.1, on: light?.style == item.0, expand: true) {
                    session.perform(.setFaderDisplayStyle(fader, item.0))
                }
            }
        }
        colourRow(L("Couleur haute", "Top color"), one, key: "light.f1.\(fader.rawValue)") { .setFaderColours(fader, $0, two) }
        colourRow(L("Couleur basse", "Bottom color"), two, key: "light.f2.\(fader.rawValue)") { .setFaderColours(fader, one, $0) }
    }

    @ViewBuilder
    private func buttonControls(_ button: DeviceButton) -> some View {
        let light = lighting?.buttons[button]
        let one = light?.colours.colourOne ?? "000000"
        let two = light?.colours.colourTwo ?? "000000"
        let offs: [(ButtonColourOffStyle, String)] = [(.dimmed, L("Atténué", "Dimmed")), (.colour2, L("Couleur 2", "Color 2")), (.dimmedColour2, L("Couleur 2 atténuée", "Dimmed color 2"))]
        colourRow(L("Couleur allumée", "On color"), one, key: "light.b1.\(button.rawValue)") { .setButtonColours(button, $0, two) }
        colourRow(L("Couleur 2", "Color 2"), two, key: "light.b2.\(button.rawValue)") { .setButtonColours(button, one, $0) }
        LabelledBlock(label: L("Quand le bouton est éteint", "When the button is off")) {
            FlowLayout(spacing: 6) {
                ForEach(offs, id: \.0) { item in
                    Chip(label: item.1, on: light?.offStyle == item.0) { session.perform(.setButtonOffStyle(button, item.0)) }
                }
            }
        }
        LabelledBlock(label: L("Aperçu sur l’appareil", "Preview on the device")) {
            HStack(spacing: 6) {
                Chip(label: L("Éteint", "Off"), on: !state.previewLit, expand: true) { state.previewLit = false }
                Chip(label: L("Allumé", "On"), on: state.previewLit, expand: true) { state.previewLit = true }
            }
        }
    }

    private var accentControls: some View {
        let accent = lighting?.simple[.accent]?.colourOne ?? "000000"
        return colourRow("Accent", accent, key: "light.accent") { .setSimpleColour(.accent, $0) }
    }

    /// Rangée de pastilles de couleur, plus la couleur libre.
    private func colourRow(_ label: String, _ current: String, key: String, command: @escaping (String) -> GoXLRCommand) -> some View {
        let shown = current.uppercased()
        return VStack(spacing: 10) {
            HStack {
                SectionLabel(label)
                Spacer()
                Text("#\(shown)").mText(12).foregroundStyle(p.txt2)
            }
            EqualGrid(items: Array(0...Self.swatches.count), columns: 6, spacing: 10) { index in
                if index < Self.swatches.count {
                    let swatch = Self.swatches[index]
                    swatchButton(swatch.hex, "\(swatch.name) \(swatch.hex)", on: shown == swatch.hex) {
                        session.perform(command(swatch.hex))
                    }
                } else {
                    freeColourButton(label) {
                        ColourPanel.shared.open(current: shown) { session.throttled(key, command($0)) }
                    }
                }
            }
        }
    }

    private func swatchButton(_ hex: String, _ label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(Color(hex: hex))
                .frame(width: 40, height: 40)
                .overlay { Circle().strokeBorder(p.line2, lineWidth: on ? 0 : 1) }
                .overlay {
                    if on {
                        Circle().strokeBorder(p.card, lineWidth: 2).padding(-2)
                        Circle().strokeBorder(p.accTxt, lineWidth: 2).padding(-4)
                    }
                }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func freeColourButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(AngularGradient(
                    colors: ["ff2d55", "ffd60a", "30d158", "64d2ff", "5e5ce6", "ff2d55"].map { Color(hex: $0) }, center: .center,
                    angle: .degrees(-90)))
                .frame(width: 40, height: 40)
                .overlay { Circle().fill(p.card).frame(width: 16, height: 16) }
        }
        .buttonStyle(PressStyle())
        .help(L("Couleur libre", "Custom color"))
        .accessibilityLabel(L("\(label) : couleur libre", "\(label): custom color"))
    }
}
