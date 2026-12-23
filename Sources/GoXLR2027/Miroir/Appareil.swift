import GoXLRKit
import SwiftUI

// Dessin de l'appareil (GoXLR Mini vue de dessus), repris à l'identique de la maquette validée :
// `GEO` (maquettes/miroir/src/logic.js) et `appareil.py`. Un seul repère, en dixièmes de
// millimètre, origine au coin haut gauche du boîtier ; viewBox -30 -160 1380 1960.

/// Cotes de l'appareil (la constante `GEO` de la maquette).
enum Geo {
    static let viewBox = CGRect(x: -30, y: -160, width: 1380, height: 1960)
    /// Points d'écran par unité du repère.
    static let scale = 0.3
    /// Marge gauche du dessin dans son conteneur de 520 points.
    static let left = 53.0
    static let container = CGSize(width: 520, height: 588)

    static let w = 1320.0, h = 1680.0, cutTop = 52.0, cutBottom = 172.0, rim = 30.0, edge = 96.0
    static let accent = (x: 660.0, y: 150.0, w: 170.0, h: 12.0)

    static let faderX: [Double] = [277.5, 532.5, 787.5, 1042.5]
    static let labelY = 298.0, volumeY = 1150.0
    static let slotY = 400.0, slotH = 680.0, slotW = 30.0
    static let dashes = 15, dashBottom = 1037.0, dashStep = 42.86, dashDx = 85.0, dashW = 40.0, dashH = 15.0
    static let capW = 112.0, capH = 180.0, cap0 = 1010.0, cap100 = 410.0
    static let zoneY = 246.0, zoneH = 926.0, zoneW = 234.0

    static let muteY = 1328.0, buttonW = 218.0, buttonH = 128.0
    static let bottomY = 1491.0, bleepX = 405.0, coughX = 915.0

    enum Socket { case optical, usb, jack, xlr }

    struct Rear {
        let index: Int
        let x, w, h, zone: Double
        let shape: Socket
    }

    /// Prises arrière, de gauche à droite : Optique, USB, Line Out, Line In, XLR.
    static let rear: [Rear] = [
        Rear(index: 5, x: 290, w: 116, h: 62, zone: 170, shape: .optical),
        Rear(index: 6, x: 488, w: 124, h: 66, zone: 180, shape: .usb),
        Rear(index: 4, x: 724, w: 84, h: 48, zone: 138, shape: .jack),
        Rear(index: 3, x: 862, w: 84, h: 48, zone: 138, shape: .jack),
        Rear(index: 0, x: 1042, w: 190, h: 82, zone: 224, shape: .xlr),
    ]

    static let frontMic = 600.0, frontPhones = 720.0, frontY = 1741.0

    /// Centre du capuchon pour un volume de 0 à 100.
    static func capY(_ percent: Double) -> Double { cap0 - (cap0 - cap100) * percent / 100 }

    /// Rectangle du repère de l'appareil, en points du conteneur (la fonction `boite` de la maquette).
    static func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
        CGRect(x: left + (x - viewBox.minX) * scale, y: (y - viewBox.minY) * scale, width: w * scale, height: h * scale)
    }
}

/// Les sept prises, dans l'ordre des indices de la maquette.
enum Jack: Int, CaseIterable {
    case xlr, miniJack, phones, lineIn, lineOut, optical, usb

    var label: String {
        switch self {
        case .xlr: "XLR"
        case .miniJack: L("3,5", "3.5")
        case .phones: L("Casque", "Phones")
        case .lineIn: L("Entrée", "In")
        case .lineOut: L("Sortie", "Out")
        case .optical: L("Optique", "Optical")
        case .usb: "USB"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .xlr: L("Micro XLR", "XLR mic")
        case .miniJack: L("Micro 3,5", "3.5 mm mic")
        case .phones: L("Casque", "Headphones")
        case .lineIn: L("Entrée Line In", "Line In input")
        case .lineOut: L("Sortie Line Out", "Line Out output")
        case .optical: L("Entrée optique (Console)", "Optical input (Console)")
        case .usb: L("Liaison USB avec le Mac", "USB link to the Mac")
        }
    }
}

/// Tout ce que le dessin montre : calculé depuis l'état de l'appareil, comparé pour ne redessiner
/// que si quelque chose a changé.
struct DeviceLook: Equatable, Sendable {
    struct Strip: Equatable, Sendable {
        var name = ""
        var percentText = ""
        /// 0 à 100.
        var volume = 0.0
        var top = RGB.black
        var bottom = RGB.black
        var style = FaderDisplayStyle.twoColour
        var muted = false
    }

    struct Lamp: Equatable, Sendable {
        var one = RGB.black
        var two = RGB.black
        var off = ButtonColourOffStyle.dimmed
        var active = false
        var blink = false
    }

    var strips: [Strip] = Array(repeating: Strip(), count: 4)
    var mutes: [Lamp] = Array(repeating: Lamp(), count: 4)
    var bleep = Lamp()
    var cough = Lamp()
    var accent = RGB.black
    /// Accent de l'app et ses variantes lisibles (prises en surbrillance).
    var acc = RGB(hex: "4000FF")
    var accText = RGB(hex: "A080FF")
    var secondaryText = RGB(hex: "B4B1C0")
    /// Vrai quand l'appareil est réduit : étiquettes grossies, pourcentages masqués.
    var mini = false
    var animation = AnimationMode.noAnimation
    var mod1 = 0.0
    var direction = WaterfallDirection.down
    var hot: [Bool] = Array(repeating: false, count: Jack.allCases.count)

    var animated: Bool { animation != .noAnimation }
    var needsClock: Bool { animated || cough.blink || mutes.contains { $0.blink } }
}

/// Chemins fixes du dessin, calculés une fois.
private enum DevicePaths {
    static func octagon(inset: Double = 0, r: Double = 14, dy: Double = 0) -> Path {
        let d = inset * 0.4142
        let w = Geo.w, h = Geo.h, ch = Geo.cutTop, cb = Geo.cutBottom
        let points: [(x: Double, y: Double)] = [
            (ch + d, inset), (w - ch - d, inset), (w - inset, ch + d), (w - inset, h - cb - d),
            (w - cb - d, h - inset), (cb + d, h - inset), (inset, h - cb - d), (inset, ch + d),
        ]
        var path = Path()
        for i in points.indices {
            let p = points[i]
            func toward(_ q: (x: Double, y: Double)) -> CGPoint {
                let dx = q.x - p.x, dyy = q.y - p.y
                let length = (dx * dx + dyy * dyy).squareRoot()
                let t = min(r, length / 3) / length
                return CGPoint(x: p.x + dx * t, y: p.y + dyy * t + dy)
            }
            let entry = toward(points[(i + points.count - 1) % points.count])
            let exit = toward(points[(i + 1) % points.count])
            if i == 0 { path.move(to: entry) } else { path.addLine(to: entry) }
            path.addQuadCurve(to: exit, control: CGPoint(x: p.x, y: p.y + dy))
        }
        path.closeSubpath()
        return path
    }

    static let shadow = octagon(inset: 0, r: 14, dy: Geo.edge + 26)
    static let rimPath = octagon()
    static let groove = octagon(inset: Geo.rim - 7, r: 12)
    static let plate = octagon(inset: Geo.rim, r: 10)

    static let frontFace: Path = {
        let w = Geo.w, h = Geo.h, cb = Geo.cutBottom, t = Geo.edge
        return SVG.path(
            "M0 \(h - cb - 16)L\(cb) \(h - 14)H\(w - cb)L\(w) \(h - cb - 16)V\(h - cb + t - 22)"
                + "L\(w - cb - 8) \(h + t - 8)Q\(w - cb - 16) \(h + t) \(w - cb - 30) \(h + t)H\(cb + 30)"
                + "Q\(cb + 16) \(h + t) \(cb + 8) \(h + t - 8)L0 \(h - cb + t - 22)Z")
    }()

    static let rearBodies: [Path] = Geo.rear.map { p in
        let g0 = p.x - p.w / 2, g1 = p.x + p.w / 2, h = p.h
        return SVG.path("M\(g0) 6V\(-h + 16)Q\(g0) \(-h) \(g0 + 16) \(-h)H\(g1 - 16)Q\(g1) \(-h) \(g1) \(-h + 16)V6Z")
    }

    static let rearDetails: [Path] = Geo.rear.map { p in
        let g0 = p.x - p.w / 2, g1 = p.x + p.w / 2, h = p.h, x = p.x
        switch p.shape {
        case .xlr: return SVG.path("M\(g0 + 14) \(-h + 24)H\(g1 - 14)M\(g0 + 14) \(-h + 40)H\(g1 - 14)")
        case .jack: return SVG.path("M\(x - 16) \(-h + 14)H\(x + 16)")
        case .usb: return SVG.path("M\(x - 30) \(-h + 16)H\(x + 30)V\(-h + 34)H\(x - 30)Z")
        case .optical:
            return SVG.path("M\(x - 26) \(-h + 16)H\(x + 26)V\(-h + 32)L\(x + 16) \(-h + 40)H\(x - 16)L\(x - 26) \(-h + 32)Z")
        }
    }

    static let micIcon = SVG.path("M-6 -12a6 6 0 0 1 12 0v7a6 6 0 0 1-12 0ZM-12 -6a12 12 0 0 0 24 0M0 6v6M-8 12h16")
    static let phonesIcon = SVG.path("M-14 7V-1a14 14 0 0 1 28 0v8M-14 1h6v11h-6ZM14 1h-6v11h6Z")

    /// Face d'un capuchon autour de y = 0, descendue de `dy`.
    static func capFace(x: Double, dy: Double = 0) -> Path {
        let w = Geo.capW / 2, h = Geo.capH / 2
        return SVG.path(
            "M\(x - w) \(-h + 9 + dy)Q\(x - w) \(-h + dy) \(x - w + 10) \(-h + dy)"
                + "Q\(x) \(-h - 7 + dy) \(x + w - 10) \(-h + dy)Q\(x + w) \(-h + dy) \(x + w) \(-h + 9 + dy)"
                + "C\(x + w - 3.5) \(-h / 3 + dy) \(x + w - 3.5) \(h / 3 + dy) \(x + w) \(h - 9 + dy)"
                + "Q\(x + w) \(h + dy) \(x + w - 10) \(h + dy)Q\(x) \(h + 9 + dy) \(x - w + 10) \(h + dy)"
                + "Q\(x - w) \(h + dy) \(x - w) \(h - 9 + dy)"
                + "C\(x - w + 3.5) \(h / 3 + dy) \(x - w + 3.5) \(-h / 3 + dy) \(x - w) \(-h + 9 + dy)Z")
    }

    struct Cap: Sendable {
        let face, skirt, glow, shadow, groove, highlight: Path
    }

    static let caps: [Cap] = Geo.faderX.map { x in
        let w = Geo.capW / 2
        return Cap(
            face: capFace(x: x), skirt: capFace(x: x, dy: 36), glow: capFace(x: x, dy: 40), shadow: capFace(x: x, dy: 48),
            groove: SVG.path("M\(x - w + 3) 0H\(x + w - 5)"), highlight: SVG.path("M\(x - w + 3) 5H\(x + w - 3)"))
    }

    static let speaker = SVG.path("M-36 -13H-21L0 -32V32L-21 13H-36Z")
    static let speakerCross = SVG.path("M11 -15L37 15M37 -15L11 15")
    static let coughMic = Path(roundedRect: CGRect(x: -14, y: -38, width: 28, height: 48), cornerRadius: 14)
    static let coughStand = SVG.path("M-26 -10a26 26 0 0 0 52 0M0 16V32M-22 34H22")
    static let coughSlash = SVG.path("M-34 24L34 -34")

    /// Motif « métal brossé » (112 × 7), répété sur la hauteur d'un capuchon.
    static func brushed(x: Double) -> (light: Path, dark: Path, faint: Path) {
        var light = Path(), dark = Path(), faint = Path()
        let left = (x - Geo.capW / 2 - 8)
        let firstTile = (left / 112).rounded(.down) * 112
        var y = (-Geo.capH / 2 - 14) - (-Geo.capH / 2 - 14).truncatingRemainder(dividingBy: 7) - 7
        while y < Geo.capH / 2 + 14 {
            var tile = firstTile
            while tile < x + Geo.capW / 2 + 8 {
                light.move(to: CGPoint(x: tile, y: y + 1)); light.addLine(to: CGPoint(x: tile + 70, y: y + 1))
                light.move(to: CGPoint(x: tile + 86, y: y + 1)); light.addLine(to: CGPoint(x: tile + 112, y: y + 1))
                dark.move(to: CGPoint(x: tile + 12, y: y + 3.4)); dark.addLine(to: CGPoint(x: tile + 96, y: y + 3.4))
                faint.move(to: CGPoint(x: tile + 34, y: y + 5.6)); faint.addLine(to: CGPoint(x: tile + 112, y: y + 5.6))
                faint.move(to: CGPoint(x: tile, y: y + 5.6)); faint.addLine(to: CGPoint(x: tile + 16, y: y + 5.6))
                tile += 112
            }
            y += 7
        }
        return (light, dark, faint)
    }

    static let brushes = Geo.faderX.map { brushed(x: $0) }
}

/// Dégradés du dessin (les `<linearGradient>` de la maquette).
private enum DeviceGradients {
    static func make(_ stops: [(Double, String, Double)]) -> Gradient {
        Gradient(stops: stops.map { .init(color: Color(hex: $0.1, opacity: $0.2), location: $0.0) })
    }

    static let body = make([(0, "2c2c33", 1), (0.5, "18181d", 1), (1, "101014", 1)])
    static let plate = make([(0, "121218", 1), (0.55, "09090d", 1), (1, "050508", 1)])
    static let sheen = make([(0, "ffffff", 0.075), (0.34, "ffffff", 0.02), (0.48, "ffffff", 0.038), (0.56, "ffffff", 0.008), (1, "ffffff", 0)])
    static let edge = make([(0, "1d1d23", 1), (1, "08080b", 1)])
    static let metal = make([
        (0, "e9eaee", 1), (0.07, "b4b5bd", 1), (0.22, "6d6e78", 1), (0.42, "a4a5ae", 1), (0.495, "cdced5", 1),
        (0.54, "e6e7eb", 1), (0.66, "7b7c86", 1), (0.86, "a9aab3", 1), (0.945, "dcdde3", 1), (1, "62636c", 1),
    ])
    static let flank = make([
        (0, "000000", 0.4), (0.14, "000000", 0.04), (0.32, "ffffff", 0.24), (0.56, "ffffff", 0),
        (0.86, "000000", 0.16), (1, "000000", 0.46),
    ])
    static let socket = make([(0, "1b1a20", 1), (0.36, "56545f", 1), (0.7, "2b2a31", 1), (1, "121115", 1)])
    static let skirt = make([(0, "000000", 0.9), (0.6, "000000", 0.9), (1, "000000", 0)])
}

/// Dessine l'appareil dans un contexte déjà placé dans le repère de la maquette.
struct DevicePainter {
    let look: DeviceLook
    /// Secondes écoulées (animations et clignotements) ; 0 quand rien ne bouge.
    let time: Double

    private static let off = RGB(hex: "1a1920")

    func draw(_ ctx: inout GraphicsContext) {
        drawBody(ctx)
        drawAccent(ctx)
        drawRear(ctx)
        drawFront(ctx)
        drawLabels(ctx)
        for index in Geo.faderX.indices { drawFader(ctx, index) }
        drawButtons(ctx)
    }

    // MARK: Aides

    /// Teinte tournée par l'animation lumineuse en cours.
    private func lit(_ colour: RGB) -> RGB {
        guard look.animated else { return colour }
        let period = look.animation == .retroRainbow ? 8.0 : 6.0
        var turn = (time / period).truncatingRemainder(dividingBy: 1)
        if look.animation == .retroRainbow { turn = (turn * 8).rounded(.down) / 8 }
        return colour.hueRotated(turn * 360)
    }

    private func blinkOpacity(_ on: Bool) -> Double {
        on && time.truncatingRemainder(dividingBy: 1) < 0.5 ? 0.35 : 1
    }

    /// Dégradé exprimé dans la boîte englobante du chemin (comme `objectBoundingBox` en SVG).
    private func shade(_ gradient: Gradient, _ path: Path, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> GraphicsContext.Shading {
        let box = path.boundingRect
        return .linearGradient(
            gradient,
            startPoint: CGPoint(x: box.minX + box.width * x1, y: box.minY + box.height * y1),
            endPoint: CGPoint(x: box.minX + box.width * x2, y: box.minY + box.height * y2))
    }

    private func blurred(_ ctx: GraphicsContext, _ radius: Double, opacity: Double = 1, _ body: (inout GraphicsContext) -> Void) {
        guard opacity > 0 else { return }
        var layer = ctx
        layer.opacity = opacity
        layer.addFilter(.blur(radius: radius))
        layer.drawLayer { body(&$0) }
    }

    /// Le filtre « halo » de la maquette : deux flous larges, un flou serré, puis le net.
    private func halo(_ ctx: GraphicsContext, _ body: (inout GraphicsContext) -> Void) {
        blurred(ctx, 17, body)
        blurred(ctx, 17, body)
        blurred(ctx, 5, body)
        var sharp = ctx
        body(&sharp)
    }

    private func text(
        _ ctx: GraphicsContext, _ string: String, x: Double, baseline: Double, size: Double,
        weight: Font.Weight = .semibold, colour: Color, opacity: Double = 1
    ) {
        guard opacity > 0, !string.isEmpty else { return }
        var layer = ctx
        layer.opacity = opacity
        let resolved = layer.resolve(Text(string).font(.system(size: size, weight: weight)).monospacedDigit().foregroundStyle(colour))
        let box = resolved.measure(in: CGSize(width: 4000, height: 4000))
        let ascent = resolved.firstBaseline(in: box)
        layer.draw(resolved, at: CGPoint(x: x - box.width / 2, y: baseline - ascent), anchor: .topLeading)
    }

    // MARK: Boîtier

    private func drawBody(_ ctx: GraphicsContext) {
        blurred(ctx, 34, opacity: 0.5) { $0.fill(DevicePaths.shadow, with: .color(Color(hex: "05040a"))) }
        ctx.fill(DevicePaths.frontFace, with: shade(DeviceGradients.edge, DevicePaths.frontFace, 0, 0, 0, 1))
        ctx.stroke(DevicePaths.frontFace, with: .color(.white.opacity(0.07)), lineWidth: 3)
        ctx.fill(DevicePaths.rimPath, with: shade(DeviceGradients.body, DevicePaths.rimPath, 0, 0, 0.25, 1))
        ctx.stroke(DevicePaths.rimPath, with: .color(.white.opacity(0.17)), lineWidth: 3.5)
        ctx.stroke(DevicePaths.groove, with: .color(.black), lineWidth: 9)
        ctx.fill(DevicePaths.plate, with: shade(DeviceGradients.plate, DevicePaths.plate, 0, 0, 0.3, 1))
        ctx.fill(
            DevicePaths.plate,
            with: .linearGradient(DeviceGradients.sheen, startPoint: .zero, endPoint: CGPoint(x: 1320, y: 900)))
        ctx.stroke(DevicePaths.plate, with: .color(.white.opacity(0.16)), lineWidth: 3)
    }

    private func drawAccent(_ ctx: GraphicsContext) {
        let a = Geo.accent
        let bar = Path(roundedRect: CGRect(x: a.x - a.w / 2, y: a.y - a.h / 2, width: a.w, height: a.h), cornerRadius: a.h / 2)
        let colour = look.accent.isBlack ? RGB(hex: "2b2a31") : lit(look.accent)
        halo(ctx) { $0.fill(bar, with: .color(colour.color)) }
    }

    // MARK: Prises

    private func drawRear(_ ctx: GraphicsContext) {
        for (i, socket) in Geo.rear.enumerated() {
            let hot = look.hot[socket.index]
            let body = DevicePaths.rearBodies[i]
            if hot { blurred(ctx, 16, opacity: 0.95) { $0.fill(body, with: .color(look.acc.color)) } }
            ctx.fill(body, with: shade(DeviceGradients.socket, body, 0, 0, 1, 0))
            ctx.stroke(body, with: .color(hot ? look.acc.color : Color(hex: "5d5a66")), lineWidth: 5)
            ctx.stroke(
                DevicePaths.rearDetails[i], with: .color(.black.opacity(0.6)),
                style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
            text(
                ctx, Jack(rawValue: socket.index)?.label ?? "", x: socket.x, baseline: -104, size: look.mini ? 58 : 38,
                colour: (hot ? look.accText : look.secondaryText).color, opacity: look.mini && !hot ? 0 : 1)
        }
    }

    private func drawFront(_ ctx: GraphicsContext) {
        let sockets: [(jack: Jack, x: Double, ring: String, icon: Path)] = [
            (.miniJack, Geo.frontMic, "c77f86", DevicePaths.micIcon),
            (.phones, Geo.frontPhones, "b9bac2", DevicePaths.phonesIcon),
        ]
        for socket in sockets {
            let hot = look.hot[socket.jack.rawValue]
            let centre = CGPoint(x: socket.x, y: Geo.frontY)
            let outer = Path(ellipseIn: CGRect(x: centre.x - 31, y: centre.y - 31, width: 62, height: 62))
            if hot { blurred(ctx, 16, opacity: 0.95) { $0.fill(outer, with: .color(look.acc.color)) } }
            var icon = ctx
            icon.translateBy(x: socket.x, y: Geo.frontY - 40)
            icon.scaleBy(x: 1.12, y: 1.12)
            icon.stroke(
                socket.icon, with: .color(hot ? look.acc.color : Color(hex: "8b8898")),
                style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            let hole = Path(ellipseIn: CGRect(x: centre.x - 22, y: centre.y - 22, width: 44, height: 44))
            ctx.fill(hole, with: .color(Color(hex: "050507")))
            ctx.stroke(hole, with: .color(Color(hex: socket.ring)), lineWidth: 9)
            if hot { ctx.stroke(outer, with: .color(look.acc.color), lineWidth: 5) }
        }
    }

    // MARK: Faders

    private func drawLabels(_ ctx: GraphicsContext) {
        for (i, x) in Geo.faderX.enumerated() {
            let strip = look.strips[i]
            let size = min(look.mini ? 66.0 : 43.0, (390.0 / Double(max(1, strip.name.count))).rounded(.down))
            text(ctx, strip.name, x: x, baseline: Geo.labelY, size: size, colour: Color(hex: "aeacb8"))
            text(ctx, strip.percentText, x: x, baseline: Geo.volumeY, size: 38, colour: Color(hex: "77748a"), opacity: look.mini ? 0 : 1)
        }
    }

    /// Couleur et opacité de chaque tiret (0 en bas), selon le volume ou le style choisi.
    private func leds(_ strip: DeviceLook.Strip) -> [(colour: RGB, opacity: Double)] {
        let total = Geo.dashes
        let rainbow = look.animated && look.animation != .simple
        let top = strip.top, bottom = strip.bottom
        func glow(_ c: RGB) -> RGB { c.mix(.white, 0.18) }
        return (0..<total).map { k in
            var colour: RGB?
            var opacity = 1.0
            if rainbow {
                colour = RGB.hsl(hue: (Double(k) * 360 / Double(total)).rounded(), lightness: 0.58)
            } else if strip.style == .twoColour {
                let part = max(0, min(1, strip.volume * Double(total) / 100 - Double(k)))
                if !bottom.isBlack, !top.isBlack {
                    colour = glow(top.mix(bottom, part))
                } else if !bottom.isBlack {
                    colour = glow(bottom)
                    opacity = part
                } else if !top.isBlack {
                    colour = glow(top)
                    opacity = 1 - part
                } else {
                    opacity = 0
                }
            } else if strip.style == .meter {
                if bottom.isBlack { opacity = 0 } else { colour = glow(bottom) }
            } else {
                colour = glow((bottom.isBlack ? Self.off : bottom).mix(top.isBlack ? Self.off : top, Double(k) / Double(total - 1)))
            }
            return (lit(colour ?? Self.off), (opacity * 100).rounded() / 100)
        }
    }

    private func dash(_ x: Double, _ k: Int, _ dx: Double) -> Path {
        let y = Geo.dashBottom - Double(k) * Geo.dashStep - Geo.dashH / 2
        return Path(roundedRect: CGRect(x: x + dx - Geo.dashW / 2, y: y, width: Geo.dashW, height: Geo.dashH), cornerRadius: 5)
    }

    private func drawFader(_ ctx: GraphicsContext, _ index: Int) {
        let x = Geo.faderX[index]
        let strip = look.strips[index]
        let slot = Path(
            roundedRect: CGRect(x: x - Geo.slotW / 2, y: Geo.slotY, width: Geo.slotW, height: Geo.slotH),
            cornerRadius: Geo.slotW / 2)
        ctx.fill(slot, with: .color(.black))
        ctx.stroke(slot, with: .color(.white.opacity(0.1)), lineWidth: 2.5)

        var unlit = Path()
        for k in 0..<Geo.dashes {
            unlit.addPath(dash(x, k, -Geo.dashDx))
            unlit.addPath(dash(x, k, Geo.dashDx))
        }
        ctx.fill(unlit, with: .color(Color(hex: "15151b")))

        let rainbow = look.animated && look.animation != .simple
        let meter = !rainbow && (strip.style == .meter || strip.style == .gradientMeter)
        let colours = leds(strip)
        var group = ctx
        group.opacity = strip.muted ? 0.22 : (look.animation == .rainbowDark ? 0.55 : 1)
        // Styles « vumètre » : la maquette masque les 38 % du haut (le vrai niveau n'est pas connu).
        let top = Geo.dashBottom - Double(Geo.dashes - 1) * Geo.dashStep - Geo.dashH / 2
        let height = Geo.dashBottom + Geo.dashH / 2 - top
        let window = CGRect(x: x - 400, y: top + (meter ? height * 0.38 : -200), width: 800, height: height + 400)
        halo(group) { layer in
            layer.clip(to: Path(window))
            for k in 0..<Geo.dashes where colours[k].opacity > 0 {
                var both = dash(x, k, -Geo.dashDx)
                both.addPath(dash(x, k, Geo.dashDx))
                layer.fill(both, with: .color(colours[k].colour.color(opacity: colours[k].opacity)))
            }
        }

        drawCap(ctx, index, strip, rainbow: rainbow)
    }

    private func drawCap(_ ctx: GraphicsContext, _ index: Int, _ strip: DeviceLook.Strip, rainbow: Bool) {
        let cap = DevicePaths.caps[index]
        var c = ctx
        c.translateBy(x: 0, y: Geo.capY(strip.volume))
        let tint = strip.bottom.isBlack ? strip.top : strip.bottom
        let tintOpacity = tint.isBlack || strip.muted || rainbow ? 0 : 0.85
        blurred(c, 16, opacity: 0.72) { $0.fill(cap.shadow, with: .color(.black)) }
        blurred(c, 16, opacity: tintOpacity) { $0.fill(cap.glow, with: .color(lit(tint).color)) }
        c.fill(cap.skirt, with: .color(Color(hex: "141419")))
        if tintOpacity > 0 { c.fill(cap.skirt, with: .color(lit(tint).color(opacity: tintOpacity))) }
        c.fill(cap.skirt, with: shade(DeviceGradients.skirt, cap.skirt, 0, 0, 0, 1))
        c.fill(cap.face, with: shade(DeviceGradients.metal, cap.face, 0, 0, 0, 1))
        c.fill(cap.face, with: shade(DeviceGradients.flank, cap.face, 0, 0, 1, 0))
        var brush = c
        brush.clip(to: cap.face)
        let lines = DevicePaths.brushes[index]
        brush.stroke(lines.light, with: .color(.white.opacity(0.09)), lineWidth: 1)
        brush.stroke(lines.dark, with: .color(.black.opacity(0.08)), lineWidth: 1)
        brush.stroke(lines.faint, with: .color(.white.opacity(0.07)), lineWidth: 0.9)
        c.stroke(cap.face, with: .color(.white.opacity(0.34)), lineWidth: 2.5)
        c.stroke(cap.groove, with: .color(Color(hex: "34353d")), lineWidth: 6)
        c.stroke(cap.highlight, with: .color(.white.opacity(0.65)), lineWidth: 2.5)
    }

    // MARK: Boutons

    private func drawButtons(_ ctx: GraphicsContext) {
        for (i, x) in Geo.faderX.enumerated() {
            drawButton(ctx, look.mutes[i], x: x, y: Geo.muteY, hueAnimated: true) { layer, ink in
                layer.fill(DevicePaths.speaker, with: .color(ink))
                layer.stroke(DevicePaths.speakerCross, with: .color(ink), style: StrokeStyle(lineWidth: 10, lineCap: .round))
            }
        }
        drawButton(ctx, look.bleep, x: Geo.bleepX, y: Geo.bottomY, hueAnimated: true) { layer, ink in
            text(layer, "!@#$?*", x: 0, baseline: 18, size: 51, weight: .bold, colour: ink)
        }
        drawButton(ctx, look.cough, x: Geo.coughX, y: Geo.bottomY, hueAnimated: true) { layer, ink in
            layer.fill(DevicePaths.coughMic, with: .color(ink))
            layer.stroke(DevicePaths.coughStand, with: .color(ink), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            layer.stroke(DevicePaths.coughSlash, with: .color(Color(hex: "08080c")), lineWidth: 18)
            layer.stroke(DevicePaths.coughSlash, with: .color(ink), style: StrokeStyle(lineWidth: 8, lineCap: .round))
        }
    }

    /// Bouton lumineux : logement noir, liseré allumé, face noire, pictogramme au centre.
    private func drawButton(
        _ ctx: GraphicsContext, _ lamp: DeviceLook.Lamp, x: Double, y: Double, hueAnimated: Bool,
        content: (GraphicsContext, Color) -> Void
    ) {
        let colour: RGB
        let strength: Double
        if lamp.active {
            (colour, strength) = (lamp.one, 1)
        } else {
            switch lamp.off {
            case .colour2: (colour, strength) = (lamp.two, 0.8)
            case .dimmed: (colour, strength) = (lamp.one, 0.28)
            case .dimmedColour2: (colour, strength) = (lamp.two, 0.34)
            }
        }
        let black = colour.isBlack
        let full = strength >= 0.5
        let shown = lit(colour)
        let haloOpacity = black ? 0 : full ? 0.9 * strength : 0.42
        let background = black ? RGB(hex: "1c1b22") : full ? shown.mix(.white, 0.06) : shown.mix(RGB(hex: "08080c"), 0.24)
        let core = black ? RGB(hex: "24232b") : full ? shown.mix(.white, 0.36) : shown.mix(.white, 0.1)
        let ink = black ? RGB(hex: "4d4a58") : full ? shown.mix(.white, 0.42) : shown.mix(.white, 0.24)

        let w = Geo.buttonW, h = Geo.buttonH
        let l = x - w / 2, t = y - h / 2
        func rect(_ m: Double, _ radius: Double, _ shorter: Double = 0) -> Path {
            Path(roundedRect: CGRect(x: l + m, y: t + m, width: w - 2 * m, height: h - 2 * m - shorter), cornerRadius: radius)
        }
        var group = ctx
        group.opacity = blinkOpacity(lamp.blink)
        group.drawLayer { layer in
            blurred(layer, 16, opacity: haloOpacity) { $0.fill(rect(2, 30), with: .color(shown.color)) }
            layer.fill(rect(-7, 31), with: .color(Color(hex: "010102")))
            layer.stroke(rect(-7, 31), with: .color(.white.opacity(0.09)), lineWidth: 2.5)
            layer.fill(rect(0, 25), with: .color(background.color))
            blurred(layer, 4, opacity: 0.6) { $0.stroke(rect(9, 18, 5), with: .color(core.color), lineWidth: 10) }
            layer.fill(rect(19, 11, 4), with: .color(Color(hex: "08080c")))
            var icon = layer
            icon.translateBy(x: x, y: y - 2)
            icon.scaleBy(x: 0.78, y: 0.78)
            content(icon, ink.color)
        }
    }
}

/// Le dessin seul, dans le conteneur de 520 × 588 points de la maquette.
struct DeviceCanvas: View {
    let look: DeviceLook
    /// Finesse du rendu : l'échelle à laquelle la scène est affichée (1 = taille de la maquette).
    var sharpness: Double = 1

    /// Marge autour du conteneur pour les halos et l'ombre, qui débordent.
    private static let bleed = 90.0

    var body: some View {
        Group {
            if look.needsClock {
                TimelineView(.periodic(from: .now, by: look.animated ? 1.0 / 15 : 0.5)) { timeline in
                    canvas(time: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                canvas(time: 0)
            }
        }
        .frame(width: Geo.container.width, height: Geo.container.height)
        .accessibilityHidden(true)
    }

    private func canvas(time: Double) -> some View {
        let bleed = Self.bleed
        let k = max(1, sharpness)
        let painter = DevicePainter(look: look, time: time)
        return Canvas(rendersAsynchronously: false) { ctx, _ in
            ctx.scaleBy(x: k, y: k)
            ctx.translateBy(x: bleed + Geo.left - Geo.viewBox.minX * Geo.scale, y: bleed - Geo.viewBox.minY * Geo.scale)
            ctx.scaleBy(x: Geo.scale, y: Geo.scale)
            painter.draw(&ctx)
        }
        .frame(width: (Geo.container.width + 2 * bleed) * k, height: (Geo.container.height + 2 * bleed) * k)
        .scaleEffect(1 / k)
        .frame(width: Geo.container.width + 2 * bleed, height: Geo.container.height + 2 * bleed)
        .frame(width: Geo.container.width, height: Geo.container.height)
        .allowsHitTesting(false)
    }
}
