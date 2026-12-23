import Foundation
import Observation
import Testing
@testable import GoXLRKit

// Mécanique de langue (français, anglais). La langue de l'app (`LanguageCenter.shared`) n'est jamais
// changée ici : les tests tournent en parallèle et d'autres comparent des textes français. On passe
// par la langue imposée à la tâche (`LanguageCenter.$override`) ou par un centre à part.

struct LangueTests {
    /// Automatique : français si la première langue préférée est le français, anglais sinon.
    @Test func choixAutomatique() {
        #expect(LanguageChoice.automatic.resolved(preferred: ["fr-FR", "en-US"]) == .french)
        #expect(LanguageChoice.automatic.resolved(preferred: ["fr"]) == .french)
        #expect(LanguageChoice.automatic.resolved(preferred: ["FR-ca"]) == .french)
        #expect(LanguageChoice.automatic.resolved(preferred: ["en-US", "fr-FR"]) == .english)
        #expect(LanguageChoice.automatic.resolved(preferred: ["de-DE", "fr-FR"]) == .english)
        #expect(LanguageChoice.automatic.resolved(preferred: []) == .english)
    }

    /// Un choix imposé ne regarde pas le système.
    @Test func choixImpose() {
        #expect(LanguageChoice.french.resolved(preferred: ["en-US"]) == .french)
        #expect(LanguageChoice.english.resolved(preferred: ["fr-FR"]) == .english)
        #expect(LanguageChoice.allCases.map(\.rawValue) == ["auto", "fr", "en"])
        #expect(LanguageChoice(rawValue: "es") == nil)
    }

    /// Sans décision de l'app, les textes sont en français (langue d'origine).
    @Test func francaisParDefaut() {
        #expect(LanguageCenter.shared.current == .french)
        #expect(L("Réglages", "Settings") == "Réglages")
    }

    @Test func texteSelonLaLangue() {
        LanguageCenter.$override.withValue(.english) {
            #expect(LanguageCenter.language == .english)
            #expect(L("Réglages", "Settings") == "Settings")
            #expect(LanguageChoice.automatic.title == "Automatic")
        }
        LanguageCenter.$override.withValue(.french) {
            #expect(L("Réglages", "Settings") == "Réglages")
            #expect(LanguageChoice.automatic.title == "Automatique")
        }
        // Les noms des deux langues ne se traduisent pas.
        #expect(LanguageChoice.french.title == "Français" && LanguageChoice.english.title == "English")
    }

    /// Seul le texte retenu est construit.
    @Test func texteNonRetenuPasConstruit() {
        var built: [String] = []
        func text(_ value: String) -> String {
            built.append(value)
            return value
        }
        LanguageCenter.$override.withValue(.english) { _ = L(text("fr"), text("en")) }
        #expect(built == ["en"])
    }

    @Test func centreAppliqueUnReglage() {
        let centre = LanguageCenter(.french)
        #expect(centre.current == .french && centre.choice == .french)
        centre.apply(.automatic, preferred: ["en-US"])
        #expect(centre.current == .english && centre.choice == .automatic)
        centre.apply(.automatic, preferred: ["fr-FR"])
        #expect(centre.current == .french && centre.choice == .automatic)
        centre.apply(.english, preferred: ["fr-FR"])
        #expect(centre.current == .english && centre.choice == .english)
    }

    /// Ce qui fait redessiner les vues : lire la langue s'observe, la changer prévient.
    @Test func changementObservable() {
        let centre = LanguageCenter(.french)
        let prevenu = Drapeau()
        withObservationTracking { _ = centre.current } onChange: { prevenu.lever() }
        centre.apply(.french)
        #expect(!prevenu.leve) // même langue : personne n'est prévenu
        centre.apply(.english)
        #expect(prevenu.leve)
    }

    /// Les raisons de `Capabilities` et les erreurs du moteur existent dans les deux langues.
    @Test func textesDuCoeur() {
        let mini = DeviceCapabilities(deviceType: .mini, firmware: VersionNumber(1, 2, 1, 49))
        let francais = mini.unavailabilityReason(for: .setRouter(.game, .streamMix2, true))
        #expect(francais == "Stream Mix 2 demande le firmware 1.3.0.0 (appareil en 1.2.1.49).")
        LanguageCenter.$override.withValue(.english) {
            #expect(mini.unavailabilityReason(for: .setRouter(.game, .streamMix2, true))
                == "Stream Mix 2 requires firmware 1.3.0.0 (device is on 1.2.1.49).")
            #expect(mini.unavailabilityReason(for: .setAnimationMode(.ripple)) == "The Ripple animation doesn't exist on the GoXLR Mini.")
            #expect(mini.unavailabilityReason(for: .setRouter(.chat, .chatMic, true)) == "The engine refuses the Chat to Chat Mic route.")
            #expect(GoXLRError.noDevice.errorDescription == "No GoXLR connected.")
            #expect(GoXLRError.engine("x").errorDescription == "The engine refused: x")
        }
        #expect(GoXLRError.noDevice.errorDescription == "Aucune GoXLR branchée.")
    }
}

private final class Drapeau: @unchecked Sendable {
    private let verrou = NSLock()
    private var valeur = false
    var leve: Bool { verrou.withLock { valeur } }
    func lever() { verrou.withLock { valeur = true } }
}
