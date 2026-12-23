import SwiftUI

/// Couleurs de la maquette Miroir (variables CSS `--card`, `--txt`…), en clair et en sombre.
/// L'accent de l'app suit la couleur d'accent de l'appareil.
struct Palette: Sendable, Equatable {
    let dark: Bool
    let accRGB: RGB
    let accTxtRGB: RGB
    let onAcc: Color

    init(dark: Bool, accentHex: String) {
        self.dark = dark
        let accent = RGB(hex: accentHex)
        accRGB = accent.isBlack ? RGB(hex: "6B6875") : accent
        accTxtRGB = dark
            ? accRGB.readable(on: RGB(hex: "2A2933"), towards: .white)
            : accRGB.readable(on: RGB(hex: "F1EFEB"), towards: .black)
        onAcc = accRGB.luminance > 0.32 ? Color(hex: "111014") : .white
    }

    var acc: Color { accRGB.color }
    var accTxt: Color { accTxtRGB.color }
    var accGlow: Color { accRGB.color(opacity: dark ? 0.55 : 0.30) }
    var accSoft: Color { accRGB.color(opacity: dark ? 0.24 : 0.12) }

    var card: Color { Color(hex: dark ? "1D1C23" : "FCFBF9") }
    var card2: Color { Color(hex: dark ? "292832" : "F1EFEB") }
    var line: Color { ink(dark ? 0.08 : 0.09) }
    var line2: Color { ink(0.2) }
    var track: Color { ink(0.14) }
    var txt: Color { Color(hex: dark ? "F4F3F8" : "1B1A20") }
    var txt2RGB: RGB { RGB(hex: dark ? "B4B1C0" : "55525D") }
    var txt2: Color { txt2RGB.color }
    var glass: Color { dark ? Color(.sRGB, red: 52 / 255, green: 50 / 255, blue: 64 / 255, opacity: 0.55) : Color.white.opacity(0.58) }
    var glassLine: Color { Color.white.opacity(dark ? 0.12 : 0.85) }
    var tabOn: Color { Color.white.opacity(dark ? 0.14 : 0.96) }
    var danger: Color { Color(hex: dark ? "D1243F" : "C8102E") }
    var shadow: Color { dark ? Color.black.opacity(0.5) : Color(.sRGB, red: 30 / 255, green: 20 / 255, blue: 50 / 255, opacity: 0.16) }

    private func ink(_ opacity: Double) -> Color {
        dark ? Color.white.opacity(opacity) : Color(.sRGB, red: 25 / 255, green: 20 / 255, blue: 40 / 255, opacity: opacity)
    }

    /// Fond « bureau » : dégradé radial centré à 34 % / 32 %.
    var desk: EllipticalGradient {
        let colours = dark ? ["201F28", "131217", "0D0C11"] : ["F6F4F0", "E6E2DC", "DCD7D0"]
        return EllipticalGradient(
            stops: [
                .init(color: Color(hex: colours[0]), location: 0),
                .init(color: Color(hex: colours[1]), location: 0.7),
                .init(color: Color(hex: colours[2]), location: 1),
            ],
            center: UnitPoint(x: 0.34, y: 0.32), startRadiusFraction: 0, endRadiusFraction: 0.97)
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette(dark: false, accentHex: "4000FF")
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}
