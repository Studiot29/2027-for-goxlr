import GoXLRKit
import SwiftUI

// Les contrôles de la maquette Studio : carte, verre, curseur, segments, interrupteur, boutons.

extension View {
    /// Texte de la maquette : taille, graisse, chiffres alignés.
    func sFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        font(.system(size: size, weight: weight)).monospacedDigit()
    }

    /// Carte (`card` de la maquette) : surface, liseré d'un point, ombre douce.
    func sCard(_ p: StudioPalette, radius: CGFloat = 14, fill: Color? = nil) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(fill ?? p.surface)
                .shadow(color: p.cardShadow, radius: 4, y: 2)
        }
        .overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(p.cardRing, lineWidth: 1)
        }
    }

    /// Fond « soft » des boutons secondaires.
    func soft(_ p: StudioPalette, radius: CGFloat = 10) -> some View {
        background { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(p.raised) }
    }

    /// Verre de la navigation (Liquid Glass), ou aplat translucide pour un rendu hors écran.
    func sGlass<S: InsettableShape>(_ shape: S) -> some View { modifier(StudioGlass(shape: shape)) }

    /// Panneau flottant (menus, panneau rapide) : surface presque opaque, forte ombre.
    func sFloating(_ p: StudioPalette, radius: CGFloat) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(p.surface)
                .shadow(color: .black.opacity(0.35), radius: 22, y: 14)
        }
        .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(p.glassLine, lineWidth: 1) }
    }
}

struct StudioGlass<S: InsettableShape>: ViewModifier {
    @Environment(\.studio) private var p
    @Environment(\.plainGlass) private var plain
    let shape: S

    func body(content: Content) -> some View {
        if plain {
            content
                .background { shape.fill(p.glass).shadow(color: Color(hex: "1E140A", opacity: 0.14), radius: 12, y: 6) }
                .overlay { shape.strokeBorder(p.glassLine, lineWidth: 1) }
        } else {
            content.glassEffect(.regular, in: shape)
        }
    }
}

/// Anneau de focus clavier.
struct SFocusRing: ViewModifier {
    @Environment(\.studio) private var p
    let focused: Bool
    var radius: CGFloat = 8

    func body(content: Content) -> some View {
        content.overlay {
            if focused {
                RoundedRectangle(cornerRadius: radius + 2, style: .continuous)
                    .strokeBorder(p.accent, lineWidth: 2)
                    .padding(-3)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// Petite légende grise (`cap`).
struct SCaption: View {
    @Environment(\.studio) private var p
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View { Text(text).sFont(11).foregroundStyle(p.ink2) }
}

/// Titre de carte (`h2`).
struct STitle: View {
    let text: String
    var size: CGFloat = 13

    init(_ text: String, size: CGFloat = 13) {
        self.text = text
        self.size = size
    }

    var body: some View {
        Text(text).sFont(size, .semibold).accessibilityAddTraits(.isHeader)
    }
}

/// Curseur horizontal de la maquette. `onChange` reçoit chaque pas du glissement (arrondi au pas).
struct SSlider: View {
    @Environment(\.studio) private var p
    @Environment(\.isEnabled) private var enabled
    @FocusState private var focused: Bool

    let label: String
    let value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var colour: Color?
    var height: CGFloat = 28
    var valueText = ""
    let onChange: (Double) -> Void

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return max(0, min(1, (value - range.lowerBound) / span))
    }

    private func set(_ raw: Double) {
        let stepped = step > 0 ? (raw / step).rounded() * step : raw
        let clamped = max(range.lowerBound, min(range.upperBound, stepped))
        if clamped != value { onChange(clamped) }
    }

    private func nudge(_ steps: Double) {
        set(value + steps * max(step, (range.upperBound - range.lowerBound) / 100))
    }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .topLeading) {
                Capsule().fill(p.track).frame(width: width, height: 4).offset(y: height / 2 - 2)
                Capsule().fill(colour ?? p.accent).frame(width: 8 + max(0, width - 16) * fraction, height: 4).offset(y: height / 2 - 2)
                Circle()
                    .fill(p.knob)
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.45), radius: 1.5, y: 1)
                    .overlay { Circle().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5) }
                    .offset(x: max(0, width - 16) * fraction, y: height / 2 - 8)
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { gesture in
                    guard enabled, width > 16 else { return }
                    let f = max(0, min(1, (gesture.location.x - 8) / (width - 16)))
                    set(range.lowerBound + f * (range.upperBound - range.lowerBound))
                })
        }
        .frame(height: height)
        .focusable(enabled)
        .focused($focused)
        .focusEffectDisabled()
        .modifier(SFocusRing(focused: focused))
        .onKeyPress(keys: [.leftArrow, .downArrow]) { _ in nudge(-1); return .handled }
        .onKeyPress(keys: [.rightArrow, .upArrow]) { _ in nudge(1); return .handled }
        .onKeyPress(.pageDown) { nudge(-10); return .handled }
        .onKeyPress(.pageUp) { nudge(10); return .handled }
        .onKeyPress(.home) { set(range.lowerBound); return .handled }
        .onKeyPress(.end) { set(range.upperBound); return .handled }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(valueText)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: nudge(1)
            case .decrement: nudge(-1)
            @unknown default: break
            }
        }
    }
}

/// Ligne « étiquette, valeur » puis curseur (`param` de la maquette).
struct SParam: View {
    @Environment(\.studio) private var p

    let label: String
    var accessibilityLabel = ""
    let text: String
    let value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var sliderHeight: CGFloat = 26
    let onChange: (Double) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(label).sFont(11).foregroundStyle(p.ink2).lineLimit(1)
                Spacer(minLength: 4)
                Text(text).sFont(11, .semibold).lineLimit(1)
            }
            .frame(height: 14)
            SSlider(
                label: accessibilityLabel.isEmpty ? label : accessibilityLabel, value: value, range: range, step: step,
                height: sliderHeight, valueText: text, onChange: onChange)
        }
    }
}

/// Groupe de segments (`segwrap`) : les `SSeg` se partagent la largeur.
struct SSegments<Content: View>: View {
    @Environment(\.studio) private var p
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 2) { content }
            .padding(2)
            .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(p.well) }
    }
}

/// Un segment (`seg`).
struct SSeg: View {
    @Environment(\.studio) private var p

    let label: String
    let on: Bool
    var height: CGFloat = 32
    var fontSize: CGFloat = 12
    var disabledReason: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .sFont(fontSize, on ? .semibold : .regular)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(on ? p.ink : p.ink2)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .background {
                    if on {
                        RoundedRectangle(cornerRadius: 8, style: .continuous).fill(p.segOn).shadow(color: .black.opacity(0.22), radius: 1.5, y: 1)
                    }
                }
        }
        .buttonStyle(PressStyle())
        .disabled(disabledReason != nil)
        .opacity(disabledReason == nil ? 1 : 0.4)
        .help(disabledReason ?? "")
        .accessibilityLabel(disabledReason.map { L("\(label), indisponible : \($0)", "\(label), unavailable: \($0)") } ?? label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Interrupteur (`sw`) : piste de 38 × 22 dans une zone de 44 × 44.
struct SSwitch: View {
    @Environment(\.studio) private var p

    let label: String
    let on: Bool
    var disabledReason: String?
    var hit: CGSize = CGSize(width: 44, height: 44)
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Capsule()
                .fill(on ? p.accent : p.track)
                .frame(width: 38, height: 22)
                .overlay(alignment: .leading) {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 18, height: 18)
                        .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1)
                        .offset(x: on ? 18 : 2)
                }
                .animation(.easeOut(duration: 0.18), value: on)
                .frame(width: hit.width, height: hit.height)
        }
        .buttonStyle(PressStyle())
        .disabled(disabledReason != nil)
        .opacity(disabledReason == nil ? 1 : 0.4)
        .help(disabledReason ?? "")
        .accessibilityLabel(label)
        .accessibilityValue(on ? L("activé", "on") : L("désactivé", "off"))
        .accessibilityHint(disabledReason ?? "")
        .accessibilityAddTraits(.isToggle)
    }
}

/// Bouton secondaire à fond « soft ».
struct SoftButton: View {
    @Environment(\.studio) private var p

    let title: String
    var glyph: String?
    var height: CGFloat = 36
    var radius: CGFloat = 10
    var padding: CGFloat = 12
    var expand = false
    var disabledReason: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let glyph { SIcon(glyph, 14) }
                Text(title).sFont(12, .semibold).lineLimit(1)
            }
            .padding(.horizontal, padding)
            .frame(maxWidth: expand ? .infinity : nil)
            .frame(height: height)
            .soft(p, radius: radius)
        }
        .buttonStyle(PressStyle())
        .disabled(disabledReason != nil)
        .opacity(disabledReason == nil ? 1 : 0.4)
        .help(disabledReason ?? "")
    }
}

/// Bouton principal, plein, à la couleur d'accent.
struct PrimaryButton: View {
    @Environment(\.studio) private var p

    let title: String
    var height: CGFloat = 36
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .sFont(12, .semibold)
                .foregroundStyle(p.onAccent)
                .padding(.horizontal, height / 2 - 2)
                .frame(height: height)
                .background { Capsule().fill(p.accent) }
        }
        .buttonStyle(PressStyle())
    }
}

/// Bouton qui ouvre un menu de Studio : il note sa place dans la scène pour y poser le menu.
struct MenuAnchor<Label: View>: View {
    let state: StudioState
    let kind: StudioState.MenuKind
    let label: String
    var value = ""
    @ViewBuilder let content: Label

    @State private var frame = CGRect.zero

    var body: some View {
        Button {
            state.menu = StudioState.MenuRequest(kind: kind, anchor: frame)
        } label: {
            content
        }
        .buttonStyle(PressStyle())
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .named(StudioScene.space))
        } action: { newValue in
            frame = newValue
        }
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityHint(L("Ouvre un menu", "Opens a menu"))
    }
}

/// Ligne « Cible … ▾ » : bouton soft qui ouvre un menu.
struct MenuRow: View {
    @Environment(\.studio) private var p

    let state: StudioState
    let kind: StudioState.MenuKind
    let title: String
    let value: String
    var height: CGFloat = 44
    var padding: CGFloat = 10

    var body: some View {
        MenuAnchor(state: state, kind: kind, label: title, value: value) {
            HStack(spacing: 6) {
                Text(title).sFont(12).foregroundStyle(p.ink2)
                Spacer(minLength: 4)
                Text(value).sFont(12, .semibold).lineLimit(1)
                SIcon(SGlyph.chevron, 13)
            }
            .padding(.horizontal, padding)
            .frame(height: height)
            .soft(p)
        }
    }
}

/// Grand bouton à appui : simple clic, ou maintien pendant `holdMilliseconds` (barre de progression).
struct HoldButton<Label: View>: View {
    let label: String
    var hint = ""
    var pressed = false
    /// Durée à tenir ; `nil` : un clic suffit.
    var holdMilliseconds: Int?
    var barColour: Color
    var radius: CGFloat = 12
    /// Avec un maintien demandé : un relâchement avant la fin compte comme un clic.
    var tapOnShortRelease = false
    /// Clic (sans maintien demandé).
    let onTap: () -> Void
    /// Maintien tenu jusqu'au bout (ou activation au clavier quand un maintien est demandé).
    var onLong: () -> Void = {}
    /// Suit le geste : vrai pendant le maintien.
    var onHolding: (Bool) -> Void = { _ in }
    @ViewBuilder let content: Label

    @State private var down = false
    @State private var holding = false
    @State private var timer: Task<Void, Never>?
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        content
            .overlay(alignment: .bottomLeading) {
                Rectangle()
                    .fill(barColour)
                    .frame(height: 4)
                    .scaleEffect(x: holding ? 1 : 0, y: 1, anchor: .leading)
                    .animation(.linear(duration: holding ? Double(holdMilliseconds ?? 0) / 1000 : 0.12), value: holding)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .scaleEffect(down ? 0.97 : 1)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard enabled, !down else { return }
                        down = true
                        guard let holdMilliseconds else { return }
                        holding = true
                        onHolding(true)
                        timer = Task {
                            try? await Task.sleep(for: .milliseconds(holdMilliseconds))
                            guard !Task.isCancelled else { return }
                            holding = false
                            onHolding(false)
                            onLong()
                        }
                    }
                    .onEnded { _ in
                        guard down else { return }
                        down = false
                        timer?.cancel()
                        timer = nil
                        if holdMilliseconds == nil {
                            onTap()
                        } else if holding {
                            holding = false
                            onHolding(false)
                            if tapOnShortRelease { onTap() }
                        }
                    })
            .focusable(enabled)
            .focused($focused)
            .focusEffectDisabled()
            .modifier(SFocusRing(focused: focused, radius: radius))
            .onKeyPress(keys: [.space, .return]) { _ in
                activate()
                return .handled
            }
            .help(hint)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .accessibilityAddTraits(pressed ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { activate() }
    }

    private func activate() {
        if holdMilliseconds == nil || tapOnShortRelease { onTap() } else { onLong() }
    }
}

/// Champ de couleur (`colorField`) : ouvre le nuancier du système.
struct ColourField: View {
    @Environment(\.studio) private var p

    let label: String
    /// « RRGGBB ».
    let hex: String
    let onPick: (String) -> Void

    var body: some View {
        Button {
            ColourPanel.shared.open(current: hex, onPick: onPick)
        } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: hex))
                    .frame(width: 30, height: 30)
                    .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(p.lineStrong, lineWidth: 1) }
                VStack(alignment: .leading, spacing: 0) {
                    Text(label).sFont(12).lineLimit(1)
                    Text("#" + hex.uppercased()).sFont(11).foregroundStyle(p.ink2)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .soft(p)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("\(label), #\(hex.uppercased())")
        .accessibilityHint(L("Ouvre le nuancier", "Opens the color picker"))
    }
}

/// Barre de niveau horizontale à segments : vert, orange (66 %), rouge (88 %). `level` de 0 à 1.
struct SLevelBar: View {
    @Environment(\.studio) private var p
    let level: Double

    var body: some View {
        let p = p
        Canvas { ctx, size in
            let lit = size.width * max(0, min(1, level))
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(p.wellSolid))
            func band(_ from: Double, _ to: Double, _ colour: String) {
                let a = size.width * from, b = min(size.width * to, lit)
                guard b > a else { return }
                ctx.fill(Path(CGRect(x: a, y: 0, width: b - a, height: size.height)), with: .color(Color(hex: colour)))
            }
            band(0, 0.66, "4FC278")
            band(0.66, 0.88, "EEA93A")
            band(0.88, 1, "E5484D")
            var x = 5.0
            while x < size.width {
                ctx.fill(Path(CGRect(x: x, y: 0, width: 2, height: size.height)), with: .color(p.surface))
                x += 7
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}
