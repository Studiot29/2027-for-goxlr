import GoXLRKit
import SwiftUI

/// Couleurs de la maquette Studio (variables CSS `--surface`, `--ink`…), en clair et en sombre.
struct StudioPalette: Sendable, Equatable {
    let dark: Bool

    private func c(_ light: String, _ dark: String) -> Color { Color(hex: self.dark ? dark : light) }

    /// Encre translucide : brun en clair, crème en sombre.
    private func veil(_ light: Double, _ dark: Double) -> Color {
        self.dark
            ? Color(.sRGB, red: 1, green: 238 / 255, blue: 214 / 255, opacity: dark)
            : Color(.sRGB, red: 62 / 255, green: 44 / 255, blue: 24 / 255, opacity: light)
    }

    var bg: Color { c("ECE7DE", "14110E") }
    var surface: Color { c("FDFBF7", "201C18") }
    var raised: Color { c("F1ECE3", "2C2721") }
    var well: Color { dark ? Color.black.opacity(0.32) : veil(0.09, 0) }
    var wellSolid: Color { c("E6E0D6", "16130F") }
    var track: Color { veil(0.14, 0.13) }
    var graph: Color { c("F6F2EA", "1A1713") }
    var line: Color { veil(0.11, 0.09) }
    var lineStrong: Color { veil(0.28, 0.26) }
    var ink: Color { c("201A14", "F5EFE5") }
    var ink2: Color { c("5C5347", "BBB1A2") }
    var ink3: Color { c("756A5D", "948A7C") }
    var accent: Color { c("B4500F", "FF9447") }
    var onAccent: Color { c("FFFFFF", "201005") }
    var danger: Color { c("C4292F", "D13A40") }
    var dangerInk: Color { c("B01F26", "FF8084") }
    var ok: Color { c("2E9E58", "4FCE7E") }
    var okInk: Color { c("1D7A41", "6FDC97") }
    var glass: Color {
        dark
            ? Color(.sRGB, red: 52 / 255, green: 45 / 255, blue: 37 / 255, opacity: 0.52)
            : Color(.sRGB, red: 1, green: 252 / 255, blue: 246 / 255, opacity: 0.62)
    }
    var glassLine: Color { dark ? veil(0, 0.12) : Color.white.opacity(0.75) }
    var knob: Color { c("FFFFFF", "F5EFE5") }
    var tint: Color { c("FBF1E4", "2A2118") }
    var stage: Color { c("DDD6CA", "0F0D0B") }
    var wash: Color { veil(0.045, 0.035) }
    var segOn: Color { c("FFFFFF", "474036") }
    var cardRing: Color { veil(0.07, 0.055) }
    var cardShadow: Color { dark ? Color.black.opacity(0.3) : veil(0.06, 0) }
    var capTop: Color { c("FFFFFF", "524A40") }
    var capBottom: Color { c("E9E3D9", "342E27") }
    var capRing: Color { dark ? Color.black.opacity(0.45) : veil(0.14, 0) }
    var capShadow: Color { dark ? Color.black.opacity(0.55) : veil(0.22, 0) }
    /// Texte posé sur une pastille de couleur de voie.
    var onChannel: Color { Color(hex: "1A130D") }
    var scrim: Color { Color(.sRGB, red: 10 / 255, green: 8 / 255, blue: 6 / 255, opacity: 0.44) }
}

private struct StudioPaletteKey: EnvironmentKey {
    static let defaultValue = StudioPalette(dark: false)
}

extension EnvironmentValues {
    var studio: StudioPalette {
        get { self[StudioPaletteKey.self] }
        set { self[StudioPaletteKey.self] = newValue }
    }
}

// MARK: - Noms et couleurs des voies (table `channels` de la maquette)

extension ChannelName {
    var studioName: String {
        switch self {
        case .mic: L("Micro", "Mic")
        case .chat: "Chat"
        case .music: L("Musique", "Music")
        case .system: L("Système", "System")
        case .lineIn: "Line In"
        case .console: "Console"
        case .game: L("Jeu", "Game")
        case .sample: "Samples"
        case .headphones: L("Casque", "Headphones")
        case .micMonitor: L("Retour micro", "Mic Monitor")
        case .lineOut: "Line Out"
        }
    }

    var studioHex: String {
        switch self {
        case .mic: "FF6F4D"
        case .chat: "2FC4B2"
        case .music: "EC5F9E"
        case .system: "EEA93A"
        case .lineIn: "93C24A"
        case .console: "7B8EF5"
        case .game: "55C372"
        case .sample: "AB80EA"
        case .headphones: "55A5DE"
        case .micMonitor: "CDA37A"
        case .lineOut: "86A3B1"
        }
    }

    var studioColour: Color { Color(hex: studioHex) }

    /// Ordre des voies dans les menus et les listes de Studio.
    static let studioOrder: [ChannelName] = [
        .mic, .chat, .music, .system, .lineIn, .console, .game, .sample, .headphones, .micMonitor, .lineOut,
    ]
}

extension InputDevice {
    /// Voie de mixage de cette entrée de routage.
    var channel: ChannelName {
        switch self {
        case .microphone: .mic
        case .chat: .chat
        case .music: .music
        case .game: .game
        case .console: .console
        case .lineIn: .lineIn
        case .system: .system
        case .samples: .sample
        }
    }

    var studioName: String { self == .microphone ? "Microphone" : channel.studioName }
}

// MARK: - Formats de la maquette (espaces insécables, vrai signe moins)

enum SFmt {
    private static let nbsp = "\u{00A0}"

    static func number(_ value: Double) -> String {
        let n = Int(value.rounded())
        return (n < 0 ? "−" : "") + "\(abs(n))"
    }

    /// « −26 dB », sans signe plus.
    static func db(_ value: Double) -> String { number(value) + nbsp + "dB" }

    /// « +5 dB », « −3 dB », « 0 dB ».
    static func signed(_ value: Double) -> String { (value.rounded() > 0 ? "+" : "") + db(value) }

    static func percent(_ value: Double) -> String { "\(Int(value.rounded()))" + L(nbsp + "%", "%") }

    static func ms(_ value: Double) -> String { "\(Int(value.rounded()))" + nbsp + "ms" }

    static func hz(_ value: Double) -> String { Fmt.hz(value).replacingOccurrences(of: " ", with: nbsp) }

    static func ratio(_ value: Double) -> String {
        let text = value >= 10 ? "\(Int(value))" : String(format: "%.1f", value)
        return L(text.replacingOccurrences(of: ".", with: ",") + nbsp + ": 1", text + ":1")
    }
}

// MARK: - Pictogrammes de la maquette (repère 24 × 24, trait de 1,7)

enum SGlyph {
    static let mix = "M5 4v16M12 4v16M19 4v16M3 15h4M10 8h4M17 13h4"
    static let mic = "M12 3a3 3 0 0 1 3 3v5a3 3 0 0 1-6 0V6a3 3 0 0 1 3-3ZM5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21M8.5 21h7"
    static let micOff = "M9 9v2a3 3 0 0 0 4.8 2.4M15 10V6a3 3 0 0 0-5.7-1.3M5.5 11a6.5 6.5 0 0 0 10 5.5M18.5 11c0 0.7-0.1 1.3-0.3 1.9M12 17.5V21M8.5 21h7M4 4l16 16"
    static let route = "M7 6a2 2 0 1 1-4 0a2 2 0 0 1 4 0ZM7 18a2 2 0 1 1-4 0a2 2 0 0 1 4 0ZM21 12a2 2 0 1 1-4 0a2 2 0 0 1 4 0ZM7 6h3c4 0 3 6 7 6M7 18h3c4 0 3-6 7-6"
    static let light = "M15.5 12a3.5 3.5 0 1 1-7 0a3.5 3.5 0 0 1 7 0ZM12 2.5v3M12 18.5v3M2.5 12h3M18.5 12h3M5.3 5.3l2.1 2.1M16.6 16.6l2.1 2.1M18.7 5.3l-2.1 2.1M7.4 16.6l-2.1 2.1"
    static let profiles = "M12 3L21 8l-9 5-9-5 9-5ZM3 12.5l9 5 9-5M3 17l9 5 9-5"
    static let settings = "M4 7h9M17 7h3M4 17h3M11 17h9M17 7a2 2 0 1 1-4 0a2 2 0 0 1 4 0ZM11 17a2 2 0 1 1-4 0a2 2 0 0 1 4 0Z"
    static let speaker = "M4 9.5h3.5L12 5.5v13L7.5 14.5H4v-5ZM15.5 9a4 4 0 0 1 0 6M18 6.5a7.5 7.5 0 0 1 0 11"
    static let speakerOff = "M4 9.5h3.5L12 5.5v13L7.5 14.5H4v-5ZM16 9.5l5 5M21 9.5l-5 5"
    static let chevron = "M7 10l5 5 5-5"
    static let check = "M5 12.5l4.5 4.5L19 7.5"
    static let lock = "M7 11h10a2 2 0 0 1 2 2v5a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-5a2 2 0 0 1 2-2ZM8 11V8a4 4 0 0 1 8 0v3"
    static let panel = "M6 4h12a3 3 0 0 1 3 3v10a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3V7a3 3 0 0 1 3-3ZM3 9h18M14 6.5h4"
    static let sun = "M16 12a4 4 0 1 1-8 0a4 4 0 0 1 8 0ZM12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6l1.4 1.4M17 17l1.4 1.4M18.4 5.6L17 7M7 17l-1.4 1.4"
    static let moon = "M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5Z"
    static let copy = "M10 8h7a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2h-7a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2ZM16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"
    static let save = "M5 4h11l3 3v13H5V4ZM8 4v5h7V4M8 20v-6h8v6"
    static let importFile = "M12 4v11M7.5 11L12 15.5L16.5 11M5 19.5h14"
    static let arrow = "M5 12h14M13.5 6.5L19 12l-5.5 5.5"
    static let close = "M6 6l12 12M18 6L6 18"
    static let bleep = "M3 12h2.5M8 8v8M12 5v14M16 8v8M18.5 12H21"
    static let cough = "M4 4l16 16M9 6a3 3 0 0 1 6 0v5M9 10v1a3 3 0 0 0 4.5 2.6M6 11a6 6 0 0 0 9.5 4.9M12 17v4"
    static let broadcast = "M12 10a2 2 0 1 0 0 4a2 2 0 0 0 0-4ZM8 8a6 6 0 0 0 0 8M16 8a6 6 0 0 1 0 8M5 5a10 10 0 0 0 0 14M19 5a10 10 0 0 1 0 14"
    static let link = "M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"
    static let plug = "M4 12h11M11 8l4 4-4 4M19 5v14"
}

/// Pictogramme de Studio.
struct SIcon: View {
    let d: String
    var size: CGFloat = 16

    init(_ d: String, _ size: CGFloat = 16) {
        self.d = d
        self.size = size
    }

    var body: some View { Icon(d: d, size: size, lineWidth: 1.7) }
}

/// Pictogramme « apparence du système » : un disque à moitié plein.
struct AutoThemeIcon: View {
    var size: CGFloat = 15

    var body: some View {
        Canvas { ctx, canvas in
            let k = canvas.width / 24
            let circle = Path(ellipseIn: CGRect(x: 3.5 * k, y: 3.5 * k, width: 17 * k, height: 17 * k))
            ctx.stroke(circle, with: .foreground, lineWidth: 1.7 * k)
            var half = Path()
            half.move(to: CGPoint(x: 12 * k, y: 3.5 * k))
            half.addArc(center: CGPoint(x: 12 * k, y: 12 * k), radius: 8.5 * k, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            half.closeSubpath()
            ctx.fill(half, with: .foreground)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
