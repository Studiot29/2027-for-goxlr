import Foundation
import GoXLRKit

/// Textes de la feuille « Licences ». Les licences du moteur sont des ressources de l'app
/// (`Contents/Resources/Licences/`, copiées par `outils/assembler.sh` depuis `vendor/goxlr-utility`).
enum Licences {
    static var disclaimer: String {
        L(
            "Application indépendante, non affiliée à TC-Helicon ni à Music Tribe. GoXLR est une marque de son propriétaire.",
            "Independent app, not affiliated with TC-Helicon or Music Tribe. GoXLR is a trademark of its owner."
        )
    }
    static var app: String { L("Licence de l’application : MIT.", "App license: MIT.") }

    /// Licence MIT de GoXLR Utility (Craig McLure, Nathan Adams).
    static var engine: String { engineText ?? missing("LICENSE") }
    /// Autorisation de Music Tribe jointe au moteur.
    static var thirdParty: String { thirdPartyText ?? missing("LICENSE-3RD-PARTY") }
    /// Vrai si les deux textes ont été trouvés (ressources de l'app, ou source du moteur).
    static let complete = engineText != nil && thirdPartyText != nil

    private static let engineText = text("LICENSE")
    private static let thirdPartyText = text("LICENSE-3RD-PARTY")

    /// Texte complet à faire défiler dans la feuille (les licences elles-mêmes ne se traduisent pas).
    static var fullText: String {
        """
        \(L("GoXLR Utility (moteur embarqué)", "GoXLR Utility (built-in engine)"))

        \(engine)

        \(L("Code et documentation de protocole (Music Tribe)", "Protocol code and documentation (Music Tribe)"))

        \(thirdParty)
        """
    }

    private static func text(_ name: String) -> String? {
        let candidates = [
            Bundle.main.url(forResource: "GoXLR-Utility-\(name)", withExtension: "txt", subdirectory: "Licences"),
            // Lancée par `swift run` depuis `app/`, l'app n'a pas de bundle : on lit la source du moteur.
            URL(fileURLWithPath: "../vendor/goxlr-utility/\(name)"),
        ]
        for case let url? in candidates {
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                return text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return nil
    }

    private static func missing(_ name: String) -> String {
        L(
            "Texte introuvable dans cette copie de l’app. Il est publié avec GoXLR Utility : https://github.com/GoXLR-on-Linux/goxlr-utility (fichier \(name)).",
            "Text not found in this copy of the app. It is published with GoXLR Utility: https://github.com/GoXLR-on-Linux/goxlr-utility (file \(name))."
        )
    }
}
