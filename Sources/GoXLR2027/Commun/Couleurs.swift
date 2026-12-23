import SwiftUI

/// Couleur du moteur (« RRGGBB ») en nombres, avec les mélanges utilisés par le dessin.
struct RGB: Sendable, Equatable, Hashable {
    var r: Double
    var g: Double
    var b: Double

    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// Accepte « RRGGBB » avec ou sans dièse ; noir si le texte est illisible.
    init(hex: String) {
        let text = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let value = text.utf8.count == 6 ? (UInt32(text, radix: 16) ?? 0) : 0
        self.init(Double((value >> 16) & 0xFF), Double((value >> 8) & 0xFF), Double(value & 0xFF))
    }

    static let white = RGB(255, 255, 255)
    static let black = RGB(0, 0, 0)

    var isBlack: Bool { r == 0 && g == 0 && b == 0 }

    /// « RRGGBB » en majuscules, le format attendu par le moteur.
    var hex: String {
        func part(_ v: Double) -> String {
            let text = String(Int(max(0, min(255, v.rounded()))), radix: 16, uppercase: true)
            return text.count == 1 ? "0" + text : text
        }
        return part(r) + part(g) + part(b)
    }

    var color: Color { Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: 1) }

    func color(opacity: Double) -> Color { Color(.sRGB, red: r / 255, green: g / 255, blue: b / 255, opacity: opacity) }

    func mix(_ other: RGB, _ t: Double) -> RGB {
        RGB(r + (other.r - r) * t, g + (other.g - g) * t, b + (other.b - b) * t)
    }

    /// Luminance relative (WCAG).
    var luminance: Double {
        func lin(_ v: Double) -> Double {
            let c = v / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    /// Variante de la couleur assez contrastée sur `background` (rapport 4,6), en la tirant vers `towards`.
    func readable(on background: RGB, towards: RGB) -> RGB {
        let l2 = background.luminance
        func ratio(_ c: RGB) -> Double {
            let l1 = c.luminance
            return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
        }
        var out = self
        var t = 0.0
        while ratio(out) < 4.6, t < 1 {
            t += 0.05
            out = mix(towards, t)
        }
        return out
    }

    /// Teinte tournée de `degrees` (pour les animations lumineuses).
    func hueRotated(_ degrees: Double) -> RGB {
        guard degrees != 0 else { return self }
        let a = degrees * .pi / 180
        let c = cos(a), s = sin(a)
        // Matrice de rotation de teinte de la spécification CSS (hue-rotate).
        let nr = r * (0.213 + c * 0.787 - s * 0.213) + g * (0.715 - c * 0.715 - s * 0.715) + b * (0.072 - c * 0.072 + s * 0.928)
        let ng = r * (0.213 - c * 0.213 + s * 0.143) + g * (0.715 + c * 0.285 + s * 0.140) + b * (0.072 - c * 0.072 - s * 0.283)
        let nb = r * (0.213 - c * 0.213 - s * 0.787) + g * (0.715 - c * 0.715 + s * 0.715) + b * (0.072 + c * 0.928 + s * 0.072)
        return RGB(max(0, min(255, nr)), max(0, min(255, ng)), max(0, min(255, nb)))
    }

    /// Couleur « hsl(h, 100 %, l) ».
    static func hsl(hue: Double, lightness: Double) -> RGB {
        let h = (hue.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
        let c = 1 - abs(2 * lightness - 1)
        let x = c * (1 - abs(h.truncatingRemainder(dividingBy: 2) - 1))
        let m = lightness - c / 2
        let (r, g, b): (Double, Double, Double) = switch Int(h) {
        case 0: (c, x, 0)
        case 1: (x, c, 0)
        case 2: (0, c, x)
        case 3: (0, x, c)
        case 4: (x, 0, c)
        default: (c, 0, x)
        }
        return RGB((r + m) * 255, (g + m) * 255, (b + m) * 255)
    }
}

extension Color {
    init(hex: String, opacity: Double = 1) {
        self = RGB(hex: hex).color(opacity: opacity)
    }
}
