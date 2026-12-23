import GoXLRKit
import SwiftUI

// GoXLRKit a une énumération `Button` (les boutons de l'appareil) : dans cette cible,
// `Button` reste le bouton SwiftUI et `DeviceButton` désigne celui de l'appareil.
typealias Button<Label: View> = SwiftUI.Button<Label>
typealias DeviceButton = GoXLRKit.Button

/// Nom montré de l'app (provisoire). L'app n'est pas affiliée à la marque GoXLR.
enum AppName {
    static let full = "2027 for GoXLR"
    static let short = "2027"
    /// Nom de la barre du haut (choix du 23/12) : notre nom d’abord, puis « GoXLR for Mac ».
    static let bar = "2027 · GoXLR for Mac"
    static let caption = "GoXLR for Mac"
}
