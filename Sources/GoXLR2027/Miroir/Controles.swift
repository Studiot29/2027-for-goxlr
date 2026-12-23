import GoXLRKit
import SwiftUI

// Les contrôles de la maquette : curseur, pastille, interrupteur, carte.

extension View {
    /// Carte de la maquette (`@card`).
    func card(_ p: Palette, radius: CGFloat = 20) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(p.card)
                .shadow(color: p.shadow, radius: 14, y: 10)
        }
        .overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(p.line, lineWidth: 1)
        }
    }

    /// Place une vue dans la scène fixe de la maquette (coin haut gauche, taille imposée).
    func place(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> some View {
        frame(width: width, height: height, alignment: .topLeading).offset(x: x, y: y)
    }

    /// Texte de la maquette : taille, graisse, chiffres alignés.
    func mText(_ size: CGFloat = 13, _ weight: Font.Weight = .regular) -> some View {
        font(.system(size: size, weight: weight)).monospacedDigit()
    }
}

/// Étiquette de section (`@label`).
struct SectionLabel: View {
    @Environment(\.palette) private var p
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).mText(12, .semibold).foregroundStyle(p.txt2)
    }
}

/// Verre de la navigation (Liquid Glass), ou aplat translucide pour un rendu hors écran.
struct NavGlass<S: InsettableShape>: ViewModifier {
    @Environment(\.palette) private var p
    @Environment(\.plainGlass) private var plain
    let shape: S

    func body(content: Content) -> some View {
        if plain {
            content
                .background { shape.fill(p.glass).shadow(color: .black.opacity(0.14), radius: 10, y: 5) }
                .overlay { shape.strokeBorder(p.glassLine, lineWidth: 1) }
        } else {
            content.glassEffect(.regular, in: shape)
        }
    }
}

extension View {
    func navGlass<S: InsettableShape>(_ shape: S) -> some View { modifier(NavGlass(shape: shape)) }
}

/// Anneau de focus clavier commun.
struct FocusRing: ViewModifier {
    @Environment(\.palette) private var p
    let focused: Bool
    var radius: CGFloat = 8

    func body(content: Content) -> some View {
        content.overlay {
            if focused {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(p.accTxt, lineWidth: 2)
                    .padding(-3)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// Curseur de la maquette. `onChange` reçoit chaque pas du glissement (déjà arrondi au pas).
struct MSlider: View {
    @Environment(\.palette) private var p
    @Environment(\.isEnabled) private var enabled
    @FocusState private var focused: Bool

    let label: String
    let value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var valueText: String = ""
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
                Capsule().fill(p.track).frame(width: width, height: 6).offset(y: 10)
                Capsule().fill(p.acc).frame(width: 8 + max(0, width - 16) * fraction, height: 6).offset(y: 10)
                Circle()
                    .fill(Color.white)
                    .frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                    .overlay { Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5) }
                    .offset(x: max(0, width - 16) * fraction - 1, y: 4)
            }
            .frame(width: width, height: 26, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { gesture in
                    guard enabled, width > 16 else { return }
                    let f = max(0, min(1, (gesture.location.x - 8) / (width - 16)))
                    set(range.lowerBound + f * (range.upperBound - range.lowerBound))
                })
        }
        .frame(height: 26)
        .focusable(enabled)
        .focused($focused)
        .focusEffectDisabled()
        .modifier(FocusRing(focused: focused))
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

/// Pastille de choix (`%chip%`).
struct Chip: View {
    @Environment(\.palette) private var p

    let label: String
    let on: Bool
    var disabled = false
    var tip = ""
    var height: CGFloat = 32
    var expand = false
    var tag = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(label).mText(13, .medium).lineLimit(1)
                if !tag.isEmpty {
                    Text(tag).mText(11, .bold).opacity(0.75)
                }
            }
            .padding(.horizontal, expand ? 8 : 12)
            .frame(maxWidth: expand ? .infinity : nil)
            .frame(height: height)
            .foregroundStyle(on ? p.onAcc : p.txt)
            .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? p.acc : p.card2) }
            .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(on ? Color.clear : p.line, lineWidth: 1) }
        }
        .buttonStyle(PressStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.36 : 1)
        .help(tip)
        .accessibilityLabel(tip.isEmpty ? label : "\(label), \(tip)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Interrupteur (`%switch%`).
struct MSwitch: View {
    @Environment(\.palette) private var p

    let label: String
    let on: Bool
    var disabled = false
    var tip = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Capsule()
                .fill(on ? p.acc : p.track)
                .frame(width: 44, height: 26)
                .overlay(alignment: .leading) {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 20, height: 20)
                        .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1)
                        .offset(x: on ? 21 : 3)
                }
                .animation(.easeOut(duration: 0.18), value: on)
        }
        .buttonStyle(PressStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .help(tip)
        .accessibilityLabel(label)
        .accessibilityValue(on ? L("activé", "on") : L("désactivé", "off"))
        .accessibilityHint(tip)
        .accessibilityAddTraits(.isToggle)
    }
}

/// Bouton large de bas de carte.
struct WideButton: View {
    @Environment(\.palette) private var p

    let title: String
    var filled = false
    var disabled = false
    var tip = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .mText(13, .semibold)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .foregroundStyle(filled ? p.onAcc : p.txt)
                .background { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(filled ? p.acc : p.card2) }
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(filled ? Color.clear : p.line, lineWidth: 1) }
        }
        .buttonStyle(PressStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .help(tip)
    }
}

/// Rangée qui passe à la ligne (les pastilles en `flex-wrap`).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(width: bounds.width, subviews: subviews)
        for (subview, origin) in zip(subviews, rows.origins) {
            subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (origins: [CGPoint], width: CGFloat, height: CGFloat) {
        var origins: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (origins, maxX, y + rowHeight)
    }
}

/// Ligne « étiquette à gauche, valeur à droite » puis curseur (gate, compresseur…).
struct SliderRow: View {
    @Environment(\.palette) private var p

    let label: String
    let accessibilityLabel: String
    let text: String
    let value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    let onChange: (Double) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(label).mText(12, .semibold).foregroundStyle(p.txt2)
                Spacer()
                Text(text).mText(12, .semibold)
            }
            MSlider(label: accessibilityLabel, value: value, range: range, step: step, valueText: text, onChange: onChange)
        }
    }
}
