import Foundation
import GoXLRKit
import Testing
@testable import GoXLR2027

// Langue de l'app : réglage de départ et textes de l'interface dans les deux langues. La langue de
// l'app n'est pas changée (tests en parallèle) : l'anglais est imposé à la tâche seulement.

@MainActor
struct LangueAppTests {
    /// Variable d'environnement d'abord, puis le réglage mémorisé ; sans fenêtre : français.
    @Test func reglageDeDepart() {
        #expect(LanguageSetting.initialChoice(environment: [:], stored: nil, headless: false) == .automatic)
        #expect(LanguageSetting.initialChoice(environment: [:], stored: "fr", headless: false) == .french)
        #expect(LanguageSetting.initialChoice(environment: [:], stored: "en", headless: false) == .english)
        #expect(LanguageSetting.initialChoice(environment: [:], stored: "inconnu", headless: false) == .automatic)
        #expect(LanguageSetting.initialChoice(environment: [:], stored: "en", headless: true) == .french)
        #expect(LanguageSetting.initialChoice(environment: ["GOXLR2027_LANGUE": "en"], stored: "fr", headless: true) == .english)
        #expect(LanguageSetting.initialChoice(environment: ["GOXLR2027_LANGUE": "auto"], stored: "en", headless: false) == .automatic)
        #expect(LanguageSetting.initialChoice(environment: ["GOXLR2027_LANGUE": "xx"], stored: "en", headless: false) == .english)
    }

    @Test func ecransDansLesDeuxLangues() {
        #expect(MiroirState.Screen.allCases.map(\.title) == ["Mixeur", "Micro", "Routage", "Lumière", "Profils", "Réglages"])
        #expect(StudioState.Screen.light.title == "Éclairage")
        LanguageCenter.$override.withValue(.english) {
            #expect(MiroirState.Screen.allCases.map(\.title) == ["Mixer", "Mic", "Routing", "Lighting", "Profiles", "Settings"])
            #expect(StudioState.Screen.allCases.map(\.title) == ["Mixer", "Mic", "Routing", "Lighting", "Profiles", "Settings"])
        }
    }

    /// Noms propres et noms des canaux du matériel : les mêmes dans les deux langues.
    @Test func nomsGardes() {
        let francais = InterfaceChoice.allCases.map(\.title) + ChannelName.allCases.map(\.label) + [AppName.full, AppName.bar]
        LanguageCenter.$override.withValue(.english) {
            #expect(InterfaceChoice.allCases.map(\.title) + ChannelName.allCases.map(\.label) + [AppName.full, AppName.bar] == francais)
            #expect(InterfaceChoice.allCases.map(\.title) == ["Miroir", "Studio"])
        }
    }

    @Test func formats() {
        let nbsp = "\u{00A0}"
        #expect(Fmt.fr(3.2) == "3,2" && SFmt.ratio(3.2) == "3,2\(nbsp): 1" && SFmt.percent(75) == "75\(nbsp)%")
        LanguageCenter.$override.withValue(.english) {
            #expect(Fmt.fr(3.2) == "3.2" && SFmt.ratio(3.2) == "3.2:1" && SFmt.percent(75) == "75%")
            #expect(Fmt.hz(1500) == "1.5 kHz" && Fmt.db(-3) == "−3 dB")
        }
    }

    /// Feuille Licences : les mentions se traduisent, le texte des licences reste tel quel.
    @Test func licences() {
        let moteur = Licences.engine
        LanguageCenter.$override.withValue(.english) {
            #expect(Licences.disclaimer == "Independent app, not affiliated with TC-Helicon or Music Tribe. GoXLR is a trademark of its owner.")
            #expect(Licences.app == "App license: MIT.")
            #expect(Licences.engine == moteur)
            #expect(Licences.fullText.contains("GoXLR Utility (built-in engine)") && Licences.fullText.contains(moteur))
        }
        #expect(Licences.fullText.contains("GoXLR Utility (moteur embarqué)"))
    }
}
