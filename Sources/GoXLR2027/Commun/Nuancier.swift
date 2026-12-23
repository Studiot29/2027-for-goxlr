import AppKit
import SwiftUI

/// Le nuancier du système, pour la « couleur libre ».
@MainActor
final class ColourPanel: NSObject {
    static let shared = ColourPanel()

    private var onPick: ((String) -> Void)?

    func open(current: String, onPick: @escaping (String) -> Void) {
        self.onPick = nil
        let rgb = RGB(hex: current)
        let panel = NSColorPanel.shared
        panel.showsAlpha = false
        panel.setTarget(self)
        panel.setAction(#selector(changed(_:)))
        panel.color = NSColor(srgbRed: rgb.r / 255, green: rgb.g / 255, blue: rgb.b / 255, alpha: 1)
        self.onPick = onPick
        panel.orderFront(nil)
    }

    @objc private func changed(_ sender: NSColorPanel) {
        guard let colour = sender.color.usingColorSpace(.sRGB) else { return }
        onPick?(RGB(colour.redComponent * 255, colour.greenComponent * 255, colour.blueComponent * 255).hex)
    }
}
