// Dessine l'icône de l'app en PNG 1024 × 1024 : `swift outils/icone.swift sortie.png`.
// Dessin original (jamais le logo GoXLR) : quatre curseurs sur une tuile claire, posés aux
// hauteurs 2, 0, 2, 7 ; le dernier porte la couleur d'accent.
import AppKit

let size = 1024.0
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ hex: UInt32, _ alpha: Double = 1) -> CGColor {
    CGColor(colorSpace: space, components: [Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255, alpha])!
}

// Tuile (grille des icônes macOS : 824 pt au centre de 1024, coins continus).
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.28))
ctx.addPath(shape)
ctx.setFillColor(color(0xF4EFE6))
ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(shape)
ctx.clip()
ctx.drawLinearGradient(
    CGGradient(colorsSpace: space, colors: [color(0xFBF8F2), color(0xE9E1D3)] as CFArray, locations: [0, 1])!,
    start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.minY), options: [])
ctx.restoreGState()

// Quatre rails, quatre curseurs : 2, 0, 2, 7 sur une échelle de 0 à 9.
let levels = [2.0, 0, 2, 7]
let railBottom = 270.0, railTop = 754.0, railWidth = 34.0
let knob = CGSize(width: 118, height: 76)
for (index, level) in levels.enumerated() {
    let x = 512 + (Double(index) - 1.5) * 164
    let rail = CGRect(x: x - railWidth / 2, y: railBottom, width: railWidth, height: railTop - railBottom)
    ctx.addPath(CGPath(roundedRect: rail, cornerWidth: railWidth / 2, cornerHeight: railWidth / 2, transform: nil))
    ctx.setFillColor(color(0x26221D))
    ctx.fillPath()

    let y = railBottom + knob.height / 2 + level / 9 * (railTop - railBottom - knob.height)
    let cap = CGRect(x: x - knob.width / 2, y: y - knob.height / 2, width: knob.width, height: knob.height)
    let accent = index == levels.count - 1
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 14, color: color(0x000000, 0.30))
    ctx.addPath(CGPath(roundedRect: cap, cornerWidth: 22, cornerHeight: 22, transform: nil))
    ctx.setFillColor(color(accent ? 0xE8552D : 0xFFFFFF))
    ctx.fillPath()
    ctx.restoreGState()
    // Repère du curseur.
    ctx.setFillColor(color(accent ? 0xFFFFFF : 0x26221D, accent ? 0.9 : 0.75))
    ctx.fill(CGRect(x: cap.minX + 22, y: y - 4, width: knob.width - 44, height: 8))
}

guard CommandLine.arguments.count == 2, let image = ctx.makeImage(),
      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
else {
    FileHandle.standardError.write(Data("usage : swift outils/icone.swift sortie.png\n".utf8))
    exit(2)
}
do {
    try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
} catch {
    FileHandle.standardError.write(Data("écriture impossible : \(error)\n".utf8))
    exit(1)
}
