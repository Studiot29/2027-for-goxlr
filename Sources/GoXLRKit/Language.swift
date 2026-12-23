import Foundation
import Observation

// Langue des textes montrés : français ou anglais. Pas de fichiers de ressources : l'app se lance
// aussi sans bundle (`swift run`), donc chaque texte est écrit dans les deux langues, dans le code,
// avec `L("français", "English")`.

/// Une langue de l'interface.
public enum AppLanguage: String, Sendable, CaseIterable {
    case french = "fr"
    case english = "en"
}

/// Le réglage « Langue » : celle du système, ou une langue imposée.
public enum LanguageChoice: String, Sendable, CaseIterable, Identifiable {
    case automatic = "auto"
    case french = "fr"
    case english = "en"

    public var id: String { rawValue }

    /// Langue obtenue. En automatique : français si la première langue préférée du Mac est le
    /// français, anglais sinon.
    public func resolved(preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        switch self {
        case .french: .french
        case .english: .english
        case .automatic: preferred.first?.lowercased().hasPrefix("fr") == true ? .french : .english
        }
    }

    /// Nom du choix, écrit dans sa propre langue (il ne se traduit pas).
    public var title: String {
        switch self {
        case .automatic: L("Automatique", "Automatic")
        case .french: "Français"
        case .english: "English"
        }
    }
}

/// La langue courante, lisible de partout (tout fil) et observable : une vue SwiftUI qui lit un
/// texte par `L(…)` se redessine quand la langue change, sans relancer l'app.
public final class LanguageCenter: Observable, @unchecked Sendable {
    /// Celle de l'app. Français tant que l'app n'a rien décidé (c'est la langue d'origine des textes).
    public static let shared = LanguageCenter()

    /// Langue imposée à la tâche en cours (tests, rendus), sans toucher à celle de l'app.
    @TaskLocal public static var override: AppLanguage?

    /// La langue à utiliser maintenant.
    public static var language: AppLanguage { override ?? shared.current }

    private let registrar = ObservationRegistrar()
    private let lock = NSLock()
    private var storedLanguage: AppLanguage
    private var storedChoice: LanguageChoice

    public init(_ language: AppLanguage = .french) {
        storedLanguage = language
        storedChoice = language == .french ? .french : .english
    }

    public var current: AppLanguage {
        registrar.access(self, keyPath: \.current)
        return lock.withLock { storedLanguage }
    }

    /// Le réglage choisi (automatique, français, anglais).
    public var choice: LanguageChoice {
        registrar.access(self, keyPath: \.choice)
        return lock.withLock { storedChoice }
    }

    /// Applique un réglage. `preferred` : les langues préférées du système, pour « automatique ».
    public func apply(_ choice: LanguageChoice, preferred: [String] = Locale.preferredLanguages) {
        let language = choice.resolved(preferred: preferred)
        let (oldChoice, oldLanguage) = lock.withLock { (storedChoice, storedLanguage) }
        if oldChoice != choice {
            registrar.withMutation(of: self, keyPath: \.choice) { lock.withLock { storedChoice = choice } }
        }
        if oldLanguage != language {
            registrar.withMutation(of: self, keyPath: \.current) { lock.withLock { storedLanguage = language } }
        }
    }
}

/// Le texte dans la langue courante. Seul le texte retenu est construit.
public func L(_ french: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String {
    LanguageCenter.language == .french ? french() : english()
}
