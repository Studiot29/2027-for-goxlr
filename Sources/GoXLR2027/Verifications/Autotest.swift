import Foundation
import GoXLRKit
import Observation

/// Vérifie les gestes de l'interface sur un état figé (le jeu d'essai du paquet), sans moteur ni
/// appareil : chaque geste doit demander exactement les commandes attendues.
@MainActor
enum Autotest {
    static func run() async -> Int32 {
        guard let status = Fixture.bundled else {
            print("Jeu d'essai introuvable : lancer depuis app/ ou donner GOXLR2027_FIXTURE=/chemin/etat-mini.json")
            return 2
        }
        // Les textes attendus ci-dessous sont en français, quelle que soit la langue demandée ; l'anglais
        // est vérifié à part, à la fin.
        LanguageCenter.shared.apply(.french)
        let session = AppSession(fixture: status)
        var failed = 0
        var passed = 0

        func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
            if ok {
                passed += 1
            } else {
                failed += 1
                print("ÉCHEC  \(name)  \(detail())")
            }
        }
        /// Un geste immédiat : compare les commandes demandées à celles attendues.
        func expect(_ name: String, _ expected: [GoXLRCommand], _ action: () -> Void) {
            session.clearJournal()
            action()
            check(name, session.journal == expected, "demandé : \(session.journal.map(\.name)) ; attendu : \(expected.map(\.name))")
        }
        /// Un glissement : les commandes partent à cadence limitée, on attend qu'elles soient parties.
        func expectDrag(_ name: String, _ expected: [GoXLRCommand], _ action: () -> Void) async {
            session.clearJournal()
            action()
            try? await Task.sleep(for: .milliseconds(120))
            check(name, session.journal == expected, "demandé : \(session.journal) ; attendu : \(expected)")
        }

        // Le jeu d'essai : Mic, Chat, Music, System sur les faders A à D ; cough en maintien ;
        // firmware 1.2.1.49 (pas de Stream Mix 2).
        check("jeu d'essai : appareil lu", session.mixer != nil && session.phase == .ready)
        check("jeu d'essai : fader A = Mic", session.channel(of: .a) == .mic)

        // Volumes
        await expectDrag("volume à 50 %", [.setVolume(.music, 128)]) { session.setVolume(.music, percent: 50) }
        check("valeur locale pendant le glissement", Int(session.percent(.music).rounded()) == 50)
        await expectDrag("volume borné à 100 %", [.setVolume(.chat, 255)]) { session.setVolume(.chat, percent: 140) }
        try? await Task.sleep(for: .milliseconds(800))
        check("la valeur locale s'efface après le glissement", session.rawVolume(.music) == Double(session.mixer?.volume(of: .music) ?? 0))

        // Cadence : 60 pas en 300 ms, environ 30 envois par seconde, le dernier gagne.
        session.clearJournal()
        for step in 1...60 {
            session.setVolume(.system, percent: Double(step))
            try? await Task.sleep(for: .milliseconds(5))
        }
        try? await Task.sleep(for: .milliseconds(150))
        let sent = session.journal
        check("cadence limitée", sent.count >= 3 && sent.count <= 16, "\(sent.count) envois pour 60 pas")
        check("dernier gagnant", sent.last == .setVolume(.system, 153), "\(String(describing: sent.last))")

        // Mutes
        expect("mute court", [.setFaderMuteState(.b, .mutedToX)]) { session.muteTap(.b) }
        expect("mute long", [.setFaderMuteState(.c, .mutedToAll)]) { session.muteLongPress(.c) }
        expect("couper le micro (bouton de l'app)", [.setFaderMuteState(.a, .mutedToAll)]) { session.toggleMic() }
        expect("cough en maintien : rien ne part", []) { session.coughTap(); session.coughLongPress() }
        check("cough en maintien : raison donnée", session.coughPressUnavailableReason != nil)
        check("cibles de mute : chat vers chat interdit", !AppSession.muteTargetAllowed(.chat, .toVoiceChat))
        check("cibles de mute : casque seulement partout", !AppSession.muteTargetAllowed(.headphones, .toStream))

        // Micro
        await expectDrag("gain d'égaliseur", [.setEqMiniGain(.equalizer1KHz, 5)]) { session.setEqGain(.equalizer1KHz, 5.2) }
        await expectDrag("gain d'égaliseur borné", [.setEqMiniGain(.equalizer8KHz, 9)]) { session.setEqGain(.equalizer8KHz, 30) }
        await expectDrag("fréquence bornée à sa bande", [.setEqMiniFreq(.equalizer90Hz, 90)]) { session.setEqFrequency(.equalizer90Hz, 4000) }
        try? await Task.sleep(for: .milliseconds(800))
        let nonFlat = MiniEqFrequencies.allCases.filter { (session.mixer?.micStatus.equaliserMini.gain[$0] ?? 0) != 0 }
        expect("mettre à plat", nonFlat.map { .setEqMiniGain($0, 0) }) { session.flattenEqualiser() }
        check("table du gate", GateTimes(uncheckedIndex: 19).milliseconds == 200 && GateTimes(uncheckedIndex: 45).milliseconds == 2000)
        check("table du ratio", CompressorRatio(uncheckedIndex: 8).ratio == 3.2)

        // Capacités
        expect("Stream Mix 2 refusé avant l'envoi", []) { session.perform(.setRouter(.microphone, .streamMix2, true)) }
        check("Stream Mix 2 : raison montrée", session.lastError?.contains("Stream Mix 2") == true, session.lastError ?? "aucune")
        check("Stream Mix 2 : sortie grisée", session.outputUnavailableReason(.streamMix2) != nil && session.outputUnavailableReason(.headphones) == nil)
        expect("Chat vers Chat Mic refusé", []) { session.perform(.setRouter(.chat, .chatMic, true)) }
        expect("route permise", [.setRouter(.music, .lineOut, false)]) { session.perform(.setRouter(.music, .lineOut, false)) }

        // Lumière
        expect("style et couleurs des 4 faders", [.setAllFaderDisplayStyle(.twoColour), .setAllFaderColours("000000", "4000FF")]) {
            session.applyFaderLightToAll(from: .a)
        }
        session.clearJournal()
        session.applyButtonLightToAll(from: .bleep)
        check("boutons : 5 autres boutons, 2 commandes chacun", session.journal.count == 10, "\(session.journal.count)")
        expect("accent déjà partout : rien", []) { session.applyAccentToAll() }

        // Profils
        expect("dupliquer le profil", [.saveProfileAs("GoXLRmini + Pod MIC (copie)")]) { _ = session.duplicateProfile() }
        expect("dupliquer le profil micro", [.saveMicProfileAs("Rode PODMIC (copie)")]) { _ = session.duplicateMicProfile() }

        // Sélection sur l'appareil
        let state = MiroirState()
        state.screen = .mic
        state.pick(.fader(.c), session: session)
        check("clic sur un fader : retour au mixeur", state.screen == .mix && state.selection == .fader(.c))
        state.screen = .light
        state.pick(.mute(.b), session: session)
        check("écran Lumière : le clic choisit le bouton", state.screen == .light && state.lightSelection == .mute(.b))
        state.screen = .route
        state.pick(.fader(.b), session: session)
        check("écran Routage : le clic choisit la ligne", state.screen == .route && state.routeRow == .chat)
        state.pick(.accent, session: session)
        check("liseré : écran Lumière, accent", state.screen == .light && state.lightSelection == .accent)
        state.pick(Jack.usb, session: session)
        check("prise USB : réglages", state.screen == .set)

        // Coupure : plus aucune commande.
        session.forcedPhase = .stale("coupure")
        expect("coupure : rien ne part", []) {
            session.muteTap(.a)
            session.setVolume(.mic, percent: 10)
            session.perform(.saveProfile)
        }
        session.forcedPhase = nil

        let miroirPassed = passed, miroirFailed = failed
        print(failed == 0 ? "Autotest Miroir : \(passed) vérifications, tout passe." : "Autotest Miroir : \(failed) échec(s) sur \(passed + failed).")

        // MARK: Studio

        try? await Task.sleep(for: .milliseconds(800))
        let studio = StudioState()
        let nbsp = "\u{00A0}"

        // Menus : source, cible, profils
        check("Studio, menu source : les 11 voies", studio.menuItems(.source(.a), session: session).count == 11)
        check("Studio, menu source : la voie du fader est cochée",
              studio.menuItems(.source(.b), session: session).first { $0.checked }?.label == "Chat")
        check("Studio, menu source : une voie déjà sur un fader le dit",
              studio.menuItems(.source(.a), session: session).first { $0.label == "Musique" }?.trailing == "C")
        expect("Studio, source : Jeu sur le fader A", [.setFader(.a, .game)]) { studio.pick("Jeu", in: .source(.a), session: session) }
        expect("Studio, source : la même voie, rien ne part", []) { studio.pick("Micro", in: .source(.a), session: session) }
        expect("Studio, cible du mute : Stream", [.setFaderMuteFunction(.a, .toStream)]) {
            studio.pick("Stream", in: .target(.a), session: session)
        }
        expect("Studio, cible du mute : chat vers chat refusé", []) { studio.pick("Chat vocal", in: .target(.b), session: session) }
        check("Studio, cible interdite : grisée avec sa raison",
              studio.menuItems(.target(.b), session: session).first { $0.label == "Chat vocal" }?.disabledReason != nil)
        expect("Studio, cible du cough : Casque", [.setCoughMuteFunction(.toPhones)]) {
            studio.pick("Casque", in: .coughTarget, session: session)
        }
        if let other = session.profiles.first(where: { $0 != session.mixer?.profileName }) {
            expect("Studio, menu profil : charger", [.loadProfile(other, true)]) { studio.pick(other, in: .profile, session: session) }
        }
        if let other = session.micProfiles.first(where: { $0 != session.mixer?.micProfileName }) {
            expect("Studio, menu profil micro : charger", [.loadMicProfile(other, true)]) {
                studio.pick(other, in: .micProfile, session: session)
            }
        }
        studio.menu = StudioState.MenuRequest(kind: .profile, anchor: .zero)
        studio.pick("Stream", in: .target(.d), session: session)
        check("Studio, choisir ferme le menu", studio.menu == nil)
        let below = StudioState.menuFrame(anchor: CGRect(x: 424, y: 70, width: 148, height: 44), count: 11)
        check("Studio, menu posé sous son bouton", below.minY == 118 && below.minX == 424 && below.width == 196, "\(below)")
        let above = StudioState.menuFrame(anchor: CGRect(x: 1100, y: 700, width: 148, height: 44), count: 5)
        check("Studio, menu retourné au-dessus s'il déborde", above.maxY <= 700 && above.maxX <= 1272, "\(above)")

        // Bouton « Couper » : appui (cible), appui long (partout)
        expect("Studio, Couper en mode Appui", [.setFaderMuteState(.d, .mutedToX)]) { session.muteTap(.d) }
        expect("Studio, Couper en mode Appui long", [.setFaderMuteState(.d, .mutedToAll)]) { session.holdMute(.d) }
        check("Studio, geste du mute : Appui par défaut", studio.mode(of: .a) == .press)
        studio.muteMode[.a] = .long
        check("Studio, geste du mute : mémorisé par fader", studio.mode(of: .a) == .long && studio.mode(of: .b) == .press)

        // Cough, bleep
        expect("Studio, cough en bascule", [.setCoughIsHold(false)]) { session.perform(.setCoughIsHold(false)) }
        await expectDrag("Studio, volume du bip", [.setSwearButtonVolume(-30)]) { session.setBleep(-30.4) }
        await expectDrag("Studio, volume du bip borné", [.setSwearButtonVolume(-36)]) { session.setBleep(-80) }

        // Micro
        expect("Studio, préréglage FetHead", [.setMicrophoneType(.condenser)]) { session.applyFetHead() }
        await expectDrag("Studio, seuil du gate borné", [.setGateThreshold(-59)]) { session.setGateThreshold(-90) }
        await expectDrag("Studio, atténuation du gate", [.setGateAttenuation(51)]) { session.setGateAttenuation(51.2) }
        await expectDrag("Studio, seuil du compresseur borné", [.setCompressorThreshold(0)]) { session.setCompressorThreshold(12) }
        await expectDrag("Studio, ratio par la table", [.setCompressorRatio(CompressorRatio(uncheckedIndex: 8))]) {
            session.setCompressorRatio(index: 8.3)
        }
        check("Studio, atténuation du gate en dB (table du moteur)",
              AppSession.gateAttenuationDb(percent: 0) == -6 && AppSession.gateAttenuationDb(percent: 51) == -18
                  && AppSession.gateAttenuationDb(percent: 99) == -30 && AppSession.gateAttenuationDb(percent: 100) == -61)
        check("Studio, atténuation : chaque ligne de la table se retrouve",
              AppSession.gateAttenuationTable.indices.filter { $0 != 24 }.allSatisfy {
                  AppSession.gateAttenuationDb(percent: AppSession.gateAttenuationPercent(tableIndex: $0)) == AppSession.gateAttenuationTable[$0]
              })
        try? await Task.sleep(for: .milliseconds(800))
        let signal = session.signalEstimate()
        check("Studio, trajet du signal cohérent",
              signal.input == session.micLevelDb && signal.afterGate <= signal.input && signal.reduction >= 0 && signal.output <= 0,
              "\(signal)")

        // Routage
        let routed = session.mixer?.isRouted(.music, to: .lineOut) ?? false
        expect("Studio, case de routage", [.setRouter(.music, .lineOut, !routed)]) { session.toggleRoute(.music, .lineOut) }
        check("Studio, Chat vers Chat Mic verrouillé", session.routeBlockReason(.chat, .chatMic) != nil)
        check("Studio, Stream Mix 2 grisé avec sa raison",
              session.routeBlockReason(.microphone, .streamMix2)?.contains("Stream Mix 2") == true
                  && session.routeBlockReason(.microphone, .headphones) == nil)
        check("Studio, Stream Mix 2 ne reçoit rien", session.inputs(routedTo: .streamMix2).isEmpty)
        check("Studio, détail d'une sortie : les entrées cochées",
              session.inputs(routedTo: .headphones) == InputDevice.allCases.filter { session.mixer?.isRouted($0, to: .headphones) == true })
        check("Studio, sorties coupées par une cible",
              AppSession.outputs(cutBy: .all) == nil && AppSession.outputs(cutBy: .toVoiceChat) == [.chatMic]
                  && AppSession.outputs(cutBy: .toStreams) == [.broadcastMix, .streamMix2])
        check("Studio, rien de coupé dans le jeu d'essai", !session.isCut(.microphone, to: .broadcastMix) && !session.channelMuted(.chat))

        // Éclairage, profils, réglages : les mêmes gestes que Miroir, depuis Studio
        expect("Studio, appliquer aux 4 faders", [.setAllFaderDisplayStyle(.twoColour), .setAllFaderColours("000000", "4000FF")]) {
            session.applyFaderLightToAll(from: .b)
        }
        expect("Studio, Ondulation refusée sur la Mini", []) { session.perform(.setAnimationMode(.ripple)) }
        check("Studio, Ondulation : raison montrée", session.reason(for: .setAnimationMode(.ripple)) != nil)
        expect("Studio, enregistrer le profil", [.saveProfile]) { session.perform(.saveProfile) }
        await expectDrag("Studio, durée de l'appui long", [.setMuteHoldDuration(750)]) {
            session.drag("hold", 750, .setMuteHoldDuration(750))
        }
        expect("Studio, mute du chat et micro du chat", [.setVCMuteAlsoMuteCM(false)]) { session.perform(.setVCMuteAlsoMuteCM(false)) }

        // Navigation et textes
        studio.panel = true
        studio.sheet = true
        studio.go(.route)
        check("Studio, changer de section ferme les surcouches", studio.screen == .route && !studio.panel && !studio.sheet && studio.menu == nil)
        check("Studio, formats", SFmt.db(-20) == "−20\(nbsp)dB" && SFmt.signed(5) == "+5\(nbsp)dB" && SFmt.ratio(3.2) == "3,2\(nbsp): 1"
            && SFmt.percent(74.6) == "75\(nbsp)%")
        check("Studio, noms des voies", ChannelName.studioOrder.count == 11 && ChannelName.micMonitor.studioName == "Retour micro")

        // Coupure : plus aucune commande depuis Studio.
        session.forcedPhase = .stale("coupure")
        expect("Studio, coupure : rien ne part", []) {
            studio.pick("Jeu", in: .source(.a), session: session)
            session.holdMute(.a)
            session.toggleRoute(.music, .lineOut)
            session.applyFetHead()
        }
        session.forcedPhase = nil

        let studioPassed = passed - miroirPassed, studioFailed = failed - miroirFailed
        print(studioFailed == 0 ? "Autotest Studio : \(studioPassed) vérifications, tout passe." : "Autotest Studio : \(studioFailed) échec(s) sur \(studioPassed + studioFailed).")

        // MARK: Langue

        // Les vérifications ci-dessus tournent en français ; celles-ci relisent les mêmes textes en anglais.
        let accents = CharacterSet(charactersIn: "éèêëàâçùûîïôœÉÈÀÇ«»")
        check("Langue : l'autotest tourne en français", LanguageCenter.language == .french && L("oui", "yes") == "oui")
        LanguageCenter.$override.withValue(.english) {
            check("Langue, anglais : L rend le second texte", L("oui", "yes") == "yes")
            check("Langue, anglais : barre des menus", session.menuBarStatus == "GoXLR Mini connected · mic open", session.menuBarStatus)
            let titles = MiroirState.Screen.allCases.map(\.title) + StudioState.Screen.allCases.map(\.title)
            check("Langue, anglais : titres des écrans",
                  titles == ["Mixer", "Mic", "Routing", "Lighting", "Profiles", "Settings", "Mixer", "Mic", "Routing", "Lighting", "Profiles", "Settings"],
                  "\(titles)")
            check("Langue, anglais : noms des interfaces gardés", InterfaceChoice.allCases.map(\.title) == ["Miroir", "Studio"])
            let reason = session.outputUnavailableReason(.streamMix2) ?? ""
            check("Langue, anglais : raison de Capabilities", reason.contains("requires firmware") && reason.rangeOfCharacter(from: accents) == nil, reason)
            check("Langue, anglais : erreur du moteur", GoXLRError.notConnected.errorDescription == "The engine isn't responding.")
            expect("Langue, anglais : menu source, Game sur le fader A", [.setFader(.a, .game)]) { studio.pick("Game", in: .source(.a), session: session) }
            check("Langue, anglais : cible interdite, raison traduite",
                  studio.menuItems(.target(.b), session: session).first { $0.label == "Voice chat" }?.disabledReason == "Chat can’t be muted to itself")
            expect("Langue, anglais : dupliquer le profil", [.saveProfileAs("GoXLRmini + Pod MIC (copy)")]) { _ = session.duplicateProfile() }
            check("Langue, anglais : formats",
                  SFmt.percent(74.6) == "75%" && SFmt.ratio(3.2) == "3.2:1" && Fmt.fr(3.2) == "3.2" && SFmt.db(-20) == "−20\(nbsp)dB"
                      && session.percentText(.music).hasSuffix("%") && !session.percentText(.music).contains(" "))
            let shown = MuteFunction.allCases.map(\.label) + OutputDevice.allCases.flatMap { [$0.label, $0.caption, $0.heardTitle] }
                + ChannelName.studioOrder.map(\.studioName) + [Licences.disclaimer, Licences.app]
            check("Langue, anglais : aucun accent français dans les libellés", shown.allSatisfy { $0.rangeOfCharacter(from: accents) == nil },
                  "\(shown.filter { $0.rangeOfCharacter(from: accents) != nil })")
        }
        check("Langue : le français revient après la portée anglaise", MiroirState.Screen.set.title == "Réglages")
        // Changement en direct : une lecture par `L` est prévenue quand la langue de l'app change.
        let notified = Flag()
        withObservationTracking { _ = L("oui", "yes") } onChange: { notified.raise() }
        LanguageCenter.shared.apply(.english)
        check("Langue : le changement prévient les vues", notified.raised && LanguageCenter.shared.choice == .english && StudioState.Screen.set.title == "Settings")
        LanguageCenter.shared.apply(.french)
        check("Langue : retour au français", LanguageCenter.shared.current == .french && StudioState.Screen.set.title == "Réglages")
        check("Langue : réglage de départ",
              LanguageSetting.initialChoice(environment: [:], stored: nil, headless: false) == .automatic
                  && LanguageSetting.initialChoice(environment: [:], stored: "en", headless: false) == .english
                  && LanguageSetting.initialChoice(environment: [:], stored: "en", headless: true) == .french
                  && LanguageSetting.initialChoice(environment: ["GOXLR2027_LANGUE": "en"], stored: "fr", headless: true) == .english)
        check("Langue : automatique suit la première langue du Mac",
              LanguageChoice.automatic.resolved(preferred: ["fr-FR", "en-US"]) == .french
                  && LanguageChoice.automatic.resolved(preferred: ["en-GB", "fr-FR"]) == .english
                  && LanguageChoice.automatic.resolved(preferred: ["de-DE"]) == .english
                  && LanguageChoice.automatic.resolved(preferred: []) == .english)
        let languagePassed = passed - miroirPassed - studioPassed, languageFailed = failed - miroirFailed - studioFailed
        print(languageFailed == 0 ? "Autotest Langue : \(languagePassed) vérifications, tout passe." : "Autotest Langue : \(languageFailed) échec(s) sur \(languagePassed + languageFailed).")
        print(failed == 0 ? "Autotest : \(passed) vérifications, tout passe." : "Autotest : \(failed) échec(s) sur \(passed + failed).")
        return failed == 0 ? 0 : 1
    }
}

/// Drapeau levé depuis un rappel `@Sendable` (autotest seulement, tout se passe sur le fil principal).
private final class Flag: @unchecked Sendable {
    private(set) var raised = false
    func raise() { raised = true }
}
