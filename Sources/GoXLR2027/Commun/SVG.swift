import SwiftUI

/// Lecture des chemins SVG de la maquette (attribut `d`) : M L H V C Q A Z, absolus et relatifs.
enum SVG {
    static func path(_ d: String) -> Path {
        var parser = Parser(bytes: Array(d.utf8))
        var path = Path()
        var current = CGPoint.zero
        var start = CGPoint.zero
        var command: UInt8 = 0

        while true {
            if let next = parser.command() {
                command = next
            } else if parser.atEnd || command == 0 || command == UInt8(ascii: "Z") || command == UInt8(ascii: "z") {
                break
            } else if command == UInt8(ascii: "M") {
                command = UInt8(ascii: "L")
            } else if command == UInt8(ascii: "m") {
                command = UInt8(ascii: "l")
            }
            let relative = command >= UInt8(ascii: "a")
            func point(_ x: Double, _ y: Double) -> CGPoint {
                relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
            }

            switch command | 0x20 {
            case UInt8(ascii: "m"):
                guard let x = parser.number(), let y = parser.number() else { return path }
                current = point(x, y)
                start = current
                path.move(to: current)
            case UInt8(ascii: "l"):
                guard let x = parser.number(), let y = parser.number() else { return path }
                current = point(x, y)
                path.addLine(to: current)
            case UInt8(ascii: "h"):
                guard let x = parser.number() else { return path }
                current = CGPoint(x: relative ? current.x + x : x, y: current.y)
                path.addLine(to: current)
            case UInt8(ascii: "v"):
                guard let y = parser.number() else { return path }
                current = CGPoint(x: current.x, y: relative ? current.y + y : y)
                path.addLine(to: current)
            case UInt8(ascii: "c"):
                guard let x1 = parser.number(), let y1 = parser.number(), let x2 = parser.number(),
                      let y2 = parser.number(), let x = parser.number(), let y = parser.number() else { return path }
                let end = point(x, y)
                path.addCurve(to: end, control1: point(x1, y1), control2: point(x2, y2))
                current = end
            case UInt8(ascii: "q"):
                guard let x1 = parser.number(), let y1 = parser.number(),
                      let x = parser.number(), let y = parser.number() else { return path }
                let end = point(x, y)
                path.addQuadCurve(to: end, control: point(x1, y1))
                current = end
            case UInt8(ascii: "a"):
                guard let rx = parser.number(), let ry = parser.number(), let rotation = parser.number(),
                      let large = parser.flag(), let sweep = parser.flag(),
                      let x = parser.number(), let y = parser.number() else { return path }
                let end = point(x, y)
                addArc(&path, from: current, to: end, rx: rx, ry: ry, rotation: rotation, large: large, sweep: sweep)
                current = end
            case UInt8(ascii: "z"):
                path.closeSubpath()
                current = start
            default:
                return path
            }
        }
        return path
    }

    /// Arc SVG (extrémités, rayons, drapeaux) converti en courbes de Bézier.
    private static func addArc(
        _ path: inout Path, from p0: CGPoint, to p1: CGPoint,
        rx: Double, ry: Double, rotation: Double, large: Bool, sweep: Bool
    ) {
        guard rx != 0, ry != 0, p0 != p1 else {
            path.addLine(to: p1)
            return
        }
        var rx = abs(rx), ry = abs(ry)
        let phi = rotation * .pi / 180
        let cosP = cos(phi), sinP = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1 = cosP * dx + sinP * dy, y1 = -sinP * dx + cosP * dy
        let lambda = x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry)
        if lambda > 1 {
            rx *= lambda.squareRoot()
            ry *= lambda.squareRoot()
        }
        let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var factor = denominator == 0 ? 0 : max(0, numerator / denominator).squareRoot()
        if large == sweep { factor = -factor }
        let cxp = factor * rx * y1 / ry, cyp = -factor * ry * x1 / rx
        let cx = cosP * cxp - sinP * cyp + (p0.x + p1.x) / 2
        let cy = sinP * cxp + cosP * cyp + (p0.y + p1.y) / 2
        let theta1 = atan2((y1 - cyp) / ry, (x1 - cxp) / rx)
        var delta = atan2((-y1 - cyp) / ry, (-x1 - cxp) / rx) - theta1
        if sweep, delta < 0 { delta += 2 * .pi } else if !sweep, delta > 0 { delta -= 2 * .pi }

        let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / Double(segments)
        let t = 4.0 / 3.0 * tan(step / 4)
        func at(_ ux: Double, _ uy: Double) -> CGPoint {
            CGPoint(x: cx + cosP * rx * ux - sinP * ry * uy, y: cy + sinP * rx * ux + cosP * ry * uy)
        }
        var theta = theta1
        for _ in 0..<segments {
            let c1 = cos(theta), s1 = sin(theta)
            let c2 = cos(theta + step), s2 = sin(theta + step)
            path.addCurve(to: at(c2, s2), control1: at(c1 - t * s1, s1 + t * c1), control2: at(c2 + t * s2, s2 - t * c2))
            theta += step
        }
    }

    private struct Parser {
        let bytes: [UInt8]
        var index = 0

        var atEnd: Bool {
            var i = index
            while i < bytes.count, Self.isSeparator(bytes[i]) { i += 1 }
            return i >= bytes.count
        }

        static func isSeparator(_ byte: UInt8) -> Bool {
            byte == 32 || byte == 44 || byte == 9 || byte == 10 || byte == 13
        }

        mutating func skipSeparators() {
            while index < bytes.count, Self.isSeparator(bytes[index]) { index += 1 }
        }

        mutating func command() -> UInt8? {
            skipSeparators()
            guard index < bytes.count else { return nil }
            let byte = bytes[index]
            let lower = byte | 0x20
            guard lower >= UInt8(ascii: "a"), lower <= UInt8(ascii: "z"), lower != UInt8(ascii: "e") else { return nil }
            index += 1
            return byte
        }

        mutating func number() -> Double? {
            skipSeparators()
            let start = index
            if index < bytes.count, bytes[index] == UInt8(ascii: "-") || bytes[index] == UInt8(ascii: "+") { index += 1 }
            var digits = false
            var dot = false
            while index < bytes.count {
                let byte = bytes[index]
                if byte >= 48, byte <= 57 {
                    digits = true
                    index += 1
                } else if byte == UInt8(ascii: "."), !dot {
                    dot = true
                    index += 1
                } else {
                    break
                }
            }
            guard digits else {
                index = start
                return nil
            }
            return Double(String(decoding: bytes[start..<index], as: UTF8.self))
        }

        mutating func flag() -> Bool? {
            skipSeparators()
            guard index < bytes.count, bytes[index] == 48 || bytes[index] == 49 else { return nil }
            defer { index += 1 }
            return bytes[index] == 49
        }
    }
}

/// Pictogramme au trait de la maquette (repère 24 × 24).
struct Icon: View {
    let d: String
    var size: CGFloat = 15
    var lineWidth: CGFloat = 1.8

    var body: some View {
        SVG.path(d)
            .applying(CGAffineTransform(scaleX: size / 24, y: size / 24))
            .stroke(style: StrokeStyle(lineWidth: lineWidth * size / 24, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Les pictogrammes de la maquette.
enum Glyph {
    static let mic = "M12 3a3 3 0 0 0-3 3v5a3 3 0 0 0 6 0V6a3 3 0 0 0-3-3ZM6 11a6 6 0 0 0 12 0M12 17v4M9 21h6"
    static let chat = "M4 5h16v11H10l-5 4v-4H4Z"
    static let music = "M9 18V6l10-2v11M9 18a3 2.5 0 1 1-6 0a3 2.5 0 0 1 6 0M19 15a3 2.5 0 1 1-6 0a3 2.5 0 0 1 6 0"
    static let game = "M7 8h10a5 5 0 0 1 4 8c-1 2-3 2-5-1H8c-2 3-4 3-5 1a5 5 0 0 1 4-8ZM8 10v4M6 12h4M16 11h.01M18 13h.01"
    static let console = "M4 6h16v12H4ZM8 10v4M6 12h4M15 11h.01M17 14h.01"
    static let lineIn = "M4 12h11M11 8l4 4-4 4M19 5v14"
    static let system = "M3 5h18v12H3ZM8 21h8M12 17v4"
    static let samples = "M4 4h7v7H4ZM13 4h7v7h-7ZM4 13h7v7H4ZM13 13h7v7h-7Z"

    static let mixer = "M6 4v16M12 4v16M18 4v16M4 9h4M10 15h4M16 8h4"
    static let route = "M4 6h5c5 0 5 12 11 12M4 18h5c5 0 5-12 11-12M17 3l3 3-3 3M17 15l3 3-3 3"
    static let light = "M12 7a5 5 0 1 0 0 10a5 5 0 0 0 0-10ZM12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M5 19l1.5-1.5M17.5 6.5L19 5"
    static let profiles = "M4 7h6l2 2h8v10H4ZM4 7V5h6l2 2"
    static let settings = "M4 7h9M17 7h3M4 17h3M11 17h9M15 5v4M9 15v4"

    static let menuPanel = "M3 5h18v14H3ZM3 9h18M14 7h.01M17.5 7h.01M13 13h5"
    static let sun = "M12 7.5a4.5 4.5 0 1 0 0 9a4.5 4.5 0 0 0 0-9ZM12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M5.3 18.7l1.4-1.4M17.3 6.7l1.4-1.4"
    static let moon = "M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5Z"
    static let interfaces = "M4 5h10v9H4ZM10 14v5h10v-9h-6"
    static let chevron = "M9 5l7 7-7 7"
    static let check = "M5 12.5l4.5 4.5L19 7.5"
    static let upload = "M12 15V4M7.5 8.5L12 4l4.5 4.5M4 15v4h16v-4"

    static let headphones = "M4 15v-3a8 8 0 0 1 16 0v3M4 15a2 2 0 0 1 2-2h1v6H6a2 2 0 0 1-2-2ZM20 15a2 2 0 0 0-2-2h-1v6h1a2 2 0 0 0 2-2Z"
    static let broadcast = "M12 10a2 2 0 1 0 0 4a2 2 0 0 0 0-4ZM8 8a6 6 0 0 0 0 8M16 8a6 6 0 0 1 0 8M5 5a10 10 0 0 0 0 14M19 5a10 10 0 0 1 0 14"
    static let lineOut = "M5 12h11M12 8l4 4-4 4M20 5v14"
    static let stream2 = "M4 6h12v12H4ZM16 10l5-3v10l-5-3"

    static let speakerOn = "M4 9h4l5-4v14l-5-4H4ZM17 8a6 6 0 0 1 0 8"
    static let speakerOff = "M4 9h4l5-4v14l-5-4H4ZM17 9l5 6M22 9l-5 6"
}
