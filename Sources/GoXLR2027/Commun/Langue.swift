import Foundation
import GoXLRKit
import SwiftUI

// Langue de l'app : français ou anglais. Les textes sont écrits dans les deux langues avec
// `L("français", "English")` (GoXLRKit) ; ce fichier porte le réglage et sa mémoire.

enum LanguageSetting {
    /// Clé du réglage mémorisé : « auto », « fr » ou « en ».
    static let key = "langue"
    /// Variable d'environnement qui impose la langue d'un lancement (captures, essais) : `fr`, `en` ou `auto`.
    static let environmentKey = "GOXLR2027_LANGUE"

    /// Le réglage à appliquer au lancement. La variable d'environnement passe avant le réglage
    /// mémorisé ; les modes sans fenêtre (captures, autotest) restent en français sans elle.
    static func initialChoice(environment: [String: String], stored: String?, headless: Bool) -> LanguageChoice {
        if let forced = environment[environmentKey].flatMap(LanguageChoice.init(rawValue:)) { return forced }
        if headless { return .french }
        return stored.flatMap(LanguageChoice.init(rawValue:)) ?? .automatic
    }

    /// À appeler une fois, avant tout affichage.
    static func start(headless: Bool) {
        let choice = initialChoice(
            environment: ProcessInfo.processInfo.environment, stored: UserDefaults.standard.string(forKey: key), headless: headless
        )
        LanguageCenter.shared.apply(choice)
    }

    /// Le réglage choisi par l'utilisateur : mémorisé, appliqué tout de suite.
    static func choose(_ choice: LanguageChoice) {
        UserDefaults.standard.set(choice.rawValue, forKey: key)
        LanguageCenter.shared.apply(choice)
    }
}

/// Comme `L`, pour un texte qui contient des morceaux mis en forme (`Text` dans le texte).
func LK(_ french: @autoclosure () -> LocalizedStringKey, _ english: @autoclosure () -> LocalizedStringKey) -> LocalizedStringKey {
    LanguageCenter.language == .french ? french() : english()
}
