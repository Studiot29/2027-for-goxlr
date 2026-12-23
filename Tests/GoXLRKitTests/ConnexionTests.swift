import Foundation
import Testing
@testable import GoXLRKit

// Tests de la connexion et du magasin contre un faux moteur local (`FauxMoteur`), sans moteur réel.

private func commande(_ i: Int) -> GoXLRCommand { .setMuteHoldDuration(UInt16(i)) }

private func guetter(_ quoi: String, max: Duration = .seconds(5), _ condition: @Sendable () -> Bool) async throws {
    let fin = ContinuousClock.now + max
    while !condition() {
        if ContinuousClock.now > fin { throw AttenteDepassee(description: "pas arrivé à temps : \(quoi)") }
        try await Task.sleep(for: .milliseconds(10))
    }
}

@Suite("DaemonSocket contre un faux moteur")
struct SocketTests {
    @Test func etatInitialEtReponses() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let socket = DaemonSocket(endpoint: moteur.endpoint)
        #expect(try await socket.connect() == (try fixture()))
        #expect(try await socket.request(.ping) == .ok)
        #expect(try await socket.request(.getMicLevel(serial: "S")) == .micLevel(0.5))

        // Un refus du moteur devient une erreur, par `request` comme par `enqueue`.
        moteur.repondre = { _ in [.reponse(.object(["Error": .string("non")]))] }
        await #expect(throws: GoXLRError.engine("non")) { try await socket.request(.command(serial: "S", .saveProfile)) }
        let refus = Boite<String>()
        socket.enqueue(.ping) { result in
            if case let .failure(error) = result { refus.ajouter("\(error)") }
        }
        try await guetter("refus par enqueue") { refus.valeurs.count == 1 }
        #expect(refus.valeurs == ["\(GoXLRError.engine("non"))"])
        #expect(await socket.pendingCount == 0)
        await socket.close()
    }

    /// Point 4 : les requêtes partent dans l'ordre des appels, même déposées d'un coup sans attendre.
    @Test func ordreDEnvoi() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let socket = DaemonSocket(endpoint: moteur.endpoint)
        _ = try await socket.connect()

        let reponses = Boite<Int>()
        for i in 0..<300 {
            socket.enqueue(.command(serial: "S", commande(i))) { result in
                if case .success(.ok) = result { reponses.ajouter(i) }
            }
        }
        try await guetter("300 réponses") { reponses.valeurs.count == 300 }
        #expect(moteur.commandes == (0..<300).map { commande($0).jsonValue })
        #expect(reponses.valeurs == Array(0..<300))
        await socket.close()
    }

    /// Point 5 : chaque requête a son échéance, la plus proche tombe la première, et rien ne reste en attente.
    @Test func delais() async throws {
        #expect(DaemonSocket.defaultTimeout(for: .command(serial: "S", .saveProfile)) > DaemonSocket.defaultTimeout(for: .getStatus))
        #expect(DaemonSocket.defaultTimeout(for: .ping) == DaemonSocket.defaultTimeout(for: .getStatus))
        #expect(DaemonSocket.defaultTimeout(for: .getMicLevel(serial: "S")) < DaemonSocket.defaultTimeout(for: .getStatus))

        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let socket = DaemonSocket(endpoint: moteur.endpoint)
        _ = try await socket.connect()
        moteur.repondre = { body in body["Command"] != nil ? [] : nil } // muet pour les commandes

        let debut = ContinuousClock.now
        let tombees = Boite<(String, Duration)>()
        for (nom, delai) in [("longue", 600), ("courte", 150), ("moyenne", 350)] {
            socket.enqueue(.command(serial: "S", .saveProfile), timeout: .milliseconds(delai)) { result in
                if case .failure(GoXLRError.timeout) = result { tombees.ajouter((nom, ContinuousClock.now - debut)) }
            }
        }
        try await guetter("requêtes parties") { moteur.commandes.count == 3 }
        #expect(await socket.pendingCount == 3)
        // Pendant ce temps le battement passe toujours.
        #expect(try await socket.request(.ping) == .ok)
        try await guetter("trois délais dépassés") { tombees.valeurs.count == 3 }
        #expect(tombees.valeurs.map(\.0) == ["courte", "moyenne", "longue"])
        for (nom, prevu) in [("courte", 150), ("moyenne", 350), ("longue", 600)] {
            let mesure = try #require(tombees.valeurs.first { $0.0 == nom }?.1)
            #expect(mesure >= .milliseconds(prevu), "\(nom) : \(mesure)")
            #expect(mesure < .milliseconds(prevu + 400), "\(nom) : \(mesure)")
        }
        #expect(await socket.pendingCount == 0)
        await #expect(throws: GoXLRError.timeout) {
            try await socket.request(.command(serial: "S", .saveProfile), timeout: .milliseconds(50))
        }
        // Une réponse qui arrive après le délai est ignorée sans dégât.
        #expect(try await socket.request(.ping) == .ok)
        await socket.close()
    }

    /// Point 3 : un état complet arrive dans le flux à sa place, entre les patchs qui l'entourent.
    @Test func etatDansLeFluxOrdonne() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let socket = DaemonSocket(endpoint: moteur.endpoint)
        _ = try await socket.connect()

        let avant = try json(#"{"Patch":[{"op":"replace","path":"/a","value":1}]}"#)
        let apres = try json(#"{"Patch":[{"op":"replace","path":"/a","value":2}]}"#)
        let nouvelEtat = try json(#"{"a":0}"#)
        moteur.repondre = { body in
            body.stringValue == "GetStatus" ? [.pousse(avant), .reponse(.object(["Status": nouvelEtat])), .pousse(apres)] : nil
        }
        #expect(try await socket.requestStatus() == nouvelEtat)
        _ = try await socket.request(.ping) // tout ce qui précède est reçu
        await socket.close(reason: "fin")

        var recu: [String] = []
        for await event in socket.events {
            switch event {
            case let .status(value): recu.append("état \(value == nouvelEtat ? "nouveau" : "initial")")
            case let .patch(operations): recu.append("patch \(operations.count == 1 && operations[0] == .replace(path: JSONPointer(tokens: ["a"]), value: .int(1)) ? "avant" : "après")")
            case let .closed(reason): recu.append("fermé : \(reason)")
            }
        }
        #expect(recu == ["état initial", "patch avant", "état nouveau", "patch après", "fermé : fin"])
    }

    @Test func moteurQuiDisparait() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let socket = DaemonSocket(endpoint: moteur.endpoint)
        _ = try await socket.connect()
        moteur.repondre = { body in body["Command"] != nil ? [] : nil }

        let echecs = Boite<String>()
        socket.enqueue(.command(serial: "S", .saveProfile)) { result in
            if case let .failure(error) = result { echecs.ajouter("\(error)") }
        }
        try await guetter("commande partie") { moteur.commandes.count == 1 }
        moteur.couper()

        var fermetures = 0
        for await event in socket.events {
            if case .closed = event { fermetures += 1 }
        }
        #expect(fermetures == 1)
        try await guetter("requête en attente libérée") { echecs.valeurs.count == 1 }
        #expect(echecs.valeurs == ["\(GoXLRError.notConnected)"])
        #expect(await socket.pendingCount == 0)
        // Après la fermeture, tout est refusé tout de suite, sans rien laisser en file.
        await #expect(throws: GoXLRError.notConnected) { try await socket.request(.ping) }
        let apres = Boite<Bool>()
        socket.enqueue(.ping) { result in
            if case .failure(GoXLRError.notConnected) = result { apres.ajouter(true) }
        }
        #expect(apres.valeurs == [true])
    }

    /// Une requête déposée avant `connect` part dès l'ouverture ; déposée sur une connexion jamais
    /// ouverte puis fermée, elle est libérée.
    @Test func fileAvantConnexion() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let socket = DaemonSocket(endpoint: moteur.endpoint)
        let reponses = Boite<Bool>()
        socket.enqueue(.ping) { result in
            if case .success(.ok) = result { reponses.ajouter(true) }
        }
        _ = try await socket.connect()
        try await guetter("ping parti à l'ouverture") { reponses.valeurs.count == 1 }
        #expect(moteur.recues.first == .string("Ping"))
        await socket.close()

        let jamais = DaemonSocket(endpoint: moteur.endpoint)
        let echecs = Boite<Bool>()
        jamais.enqueue(.ping) { result in
            if case .failure(GoXLRError.notConnected) = result { echecs.ajouter(true) }
        }
        await jamais.close()
        try await guetter("requête libérée à la fermeture") { echecs.valeurs.count == 1 }
    }
}

@Suite("Magasin contre un faux moteur")
@MainActor
struct MagasinConnecteTests {
    /// Magasin réglé pour des tests rapides, branché sur le faux moteur.
    private func magasin(_ moteur: FauxMoteur, battement: Duration = .seconds(60)) -> GoXLRStore {
        let store = GoXLRStore(endpoint: moteur.endpoint)
        store.reconnectDelay = .milliseconds(50)
        store.heartbeatInterval = battement
        return store
    }

    private func etat(musique: Int) throws -> JSONValue {
        try fixture().applying(patch(#"[{"op":"replace","path":"/mixers/MASQUE/levels/volumes/Music","value":\#(musique)}]"#))
    }

    /// Point 8 : la boucle de reconnexion, moteur absent au départ, puis présent, puis coupé, puis revenu.
    @Test func reconnexion() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        let port = try await moteur.demarrer()
        moteur.couper()

        let store = magasin(moteur)
        #expect(store.connection == .idle)
        store.start()
        try await attendre("moteur absent vu") { if case .disconnected = store.connection { true } else { false } }
        #expect(store.availability == .engineUnreachable)
        #expect(store.mixer == nil)

        try await moteur.demarrer(port: port)
        try await attendre("première connexion") { store.availability == .ready }
        #expect(store.connection == .connected)
        #expect(store.mixer?.volume(of: .music) == 89)

        try moteur.pousser(patch: #"[{"op":"replace","path":"/mixers/MASQUE/levels/volumes/Music","value":120}]"#)
        try await attendre("patch appliqué") { store.mixer?.volume(of: .music) == 120 }
        #expect(store.patchCount == 1)

        moteur.couper()
        try await attendre("coupure vue") { store.availability == .engineUnreachable }
        // Le dernier état reste lisible pendant la coupure.
        #expect(store.mixer?.volume(of: .music) == 120)

        moteur.etat = try etat(musique: 10)
        try await moteur.demarrer(port: port)
        try await attendre("reconnexion") { store.availability == .ready && store.mixer?.volume(of: .music) == 10 }

        store.stop()
        #expect(store.connection == .idle)
        #expect(store.availability == .engineUnreachable)
    }

    /// Point 1 : un état qui ne se décode plus est signalé, l'ancien n'est plus présenté comme à jour.
    @Test func etatIllisibleSignale() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let store = magasin(moteur, battement: .milliseconds(40))
        store.start()
        try await attendre("connexion") { store.availability == .ready }
        #expect(!store.stateIsUnreadable)

        moteur.etat = try json(#"{"illisible":true}"#)
        try await attendre("état illisible signalé") { store.availability == .stateUnreadable }
        #expect(store.stateIsUnreadable)
        #expect(store.connection == .connected)
        #expect(store.lastError?.contains("illisible") == true)
        #expect(store.mixer?.volume(of: .music) == 89) // dernier état lu, périmé

        moteur.etat = try etat(musique: 33)
        try await attendre("état relu") { store.availability == .ready }
        #expect(!store.stateIsUnreadable)
        #expect(store.lastError == nil)
        #expect(store.mixer?.volume(of: .music) == 33)
        store.stop()
    }

    /// Un premier état illisible n'est pas pris pour « aucun appareil ».
    @Test func premierEtatIllisible() async throws {
        let moteur = FauxMoteur(etat: try json(#"{"illisible":true}"#))
        try await moteur.demarrer()
        let store = magasin(moteur)
        store.start()
        try await attendre("connexion") { store.connection == .connected }
        #expect(store.availability == .stateUnreadable)
        #expect(store.status == nil)
        store.stop()
    }

    /// Point 3 : après un patch inapplicable, l'état redemandé est pris à sa place dans le flux.
    /// Le patch arrivé avant lui est ignoré (déjà compris), celui arrivé après s'y applique.
    @Test func relectureDansLOrdreDesPatchs() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let store = magasin(moteur)
        store.start()
        try await attendre("connexion") { store.availability == .ready }

        let frais = try etat(musique: 50)
        let perime = try json(#"{"Patch":[{"op":"replace","path":"/mixers/MASQUE/levels/volumes/Music","value":1}]}"#)
        let suivant = try json(#"{"Patch":[{"op":"replace","path":"/mixers/MASQUE/levels/volumes/Chat","value":7}]}"#)
        moteur.repondre = { body in
            body.stringValue == "GetStatus" ? [.pousse(perime), .reponse(.object(["Status": frais])), .pousse(suivant)] : nil
        }
        try moteur.pousser(patch: #"[{"op":"remove","path":"/mixers/ABSENT"}]"#)

        try await attendre("relecture puis patch suivant") { store.mixer?.volume(of: .chat) == 7 }
        #expect(store.mixer?.volume(of: .music) == 50)
        #expect(store.resyncCount == 1)
        #expect(store.patchCount == 1)
        #expect(moteur.recues.filter { $0.stringValue == "GetStatus" }.count == 2) // connexion + relecture
        store.stop()
    }

    /// Même règle, sans réseau : l'ordre d'arrivée décide.
    @Test func ordreEtatEtPatchsSansReseau() throws {
        let store = GoXLRStore()
        store.receive(status: try fixture())
        #expect(!store.receive(patch: try patch(#"[{"op":"remove","path":"/mixers/ABSENT"}]"#)))
        // En attente de l'état complet : ce patch est ignoré, sans redemander une relecture de plus.
        #expect(store.receive(patch: try patch(#"[{"op":"replace","path":"/mixers/MASQUE/levels/volumes/Music","value":1}]"#)))
        #expect(store.mixer?.volume(of: .music) == 89)
        store.receive(status: try etat(musique: 50))
        #expect(store.receive(patch: try patch(#"[{"op":"replace","path":"/mixers/MASQUE/levels/volumes/Chat","value":7}]"#)))
        #expect(store.mixer?.volume(of: .music) == 50)
        #expect(store.mixer?.volume(of: .chat) == 7)
        #expect(store.resyncCount == 1)
        #expect(store.patchCount == 1)
    }

    /// Point 4 : `perform` appelé en rafale envoie dans l'ordre des appels.
    @Test func performDansLOrdre() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let store = magasin(moteur)
        store.start()
        try await attendre("connexion") { store.availability == .ready }

        for i in 0..<200 { store.perform(commande(i)) }
        try await attendre("200 commandes reçues") { moteur.commandes.count == 200 }
        #expect(moteur.commandes == (0..<200).map { commande($0).jsonValue })
        #expect(moteur.recues("Command").allSatisfy { $0[0] == .string("MASQUE") })
        #expect(store.lastError == nil)

        // Un refus du moteur arrive dans `lastError`, un refus local aussi, sans rien envoyer.
        moteur.repondre = { body in body["Command"] != nil ? [.reponse(.object(["Error": .string("refusé")]))] : nil }
        store.perform(.saveProfile)
        try await attendre("refus du moteur") { store.lastError?.contains("refusé") == true }
        store.perform(.setRouter(.game, .streamMix2, true))
        #expect(store.lastError?.contains("1.3.0.0") == true)
        #expect(moteur.commandes.count == 201)
        store.stop()
    }

    /// Point 5 : un vumètre appelé plus vite que le moteur ne répond n'accumule rien.
    @Test func vumetreSansAccumulation() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let store = magasin(moteur)
        store.start()
        try await attendre("connexion") { store.availability == .ready }
        #expect(try await store.micLevel() == 0.5)
        #expect(moteur.recues("GetMicLevel").count == 1)

        moteur.repondre = { body in body["GetMicLevel"] != nil ? [] : nil } // moteur muet
        let echecs = Boite<String>()
        for _ in 0..<60 {
            Task {
                do { _ = try await store.micLevel() } catch { echecs.ajouter("\(error)") }
            }
        }
        try await Task.sleep(for: .milliseconds(300))
        // Soixante appels pendant le silence du moteur : une seule requête de plus est partie.
        #expect(moteur.recues("GetMicLevel").count == 2)
        // Le délai court du vumètre libère tout le monde, d'un seul coup.
        try await attendre("délai du vumètre") { echecs.valeurs.count == 60 }
        #expect(Set(echecs.valeurs) == ["\(GoXLRError.timeout)"])
        #expect(moteur.recues("GetMicLevel").count == 2)

        moteur.repondre = nil
        #expect(try await store.micLevel() == 0.5)
        #expect(moteur.recues("GetMicLevel").count == 3)
        store.stop()
    }

    /// Point 7 : valeur locale pendant le glissement, envoi à cadence limitée, dernier gagnant.
    @Test func curseur() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let store = magasin(moteur)
        store.sliderSendInterval = .milliseconds(300)
        store.sliderReleaseHold = .milliseconds(50)
        store.start()
        try await attendre("connexion") { store.availability == .ready }
        #expect(store.displayedVolume(of: .music) == 89)
        #expect(store.slidingValue(.volume(.music)) == nil)

        func volumes() -> [JSONValue] { moteur.commandes.compactMap { $0["SetVolume"]?[1] } }

        // Cent mouvements d'un coup : la valeur locale suit, une seule commande part tout de suite.
        for valeur in 1...100 { store.slideVolume(.music, to: UInt8(valeur)) }
        #expect(store.slidingValue(.volume(.music)) == 100)
        #expect(store.displayedVolume(of: .music) == 100)
        #expect(store.displayedVolume(of: .chat) == store.mixer?.volume(of: .chat))
        #expect(store.mixer?.volume(of: .music) == 89) // l'état du moteur n'est pas touché localement
        try await attendre("première valeur partie") { volumes().count == 1 }
        // Puis la dernière, après l'écart minimal ; les 98 valeurs du milieu sont abandonnées.
        try await attendre("dernière valeur partie") { volumes().count == 2 }
        #expect(volumes() == [.int(1), .int(100)])
        try await Task.sleep(for: .milliseconds(400))
        #expect(volumes() == [.int(1), .int(100)])
        #expect(store.displayedVolume(of: .music) == 100) // toujours en glissement

        // Relâchement : la dernière valeur part sans attendre l'écart, puis le moteur reprend la main.
        store.slideVolume(.music, to: 150)
        store.slideVolume(.music, to: 155)
        store.slideVolume(.music, to: 160)
        store.endVolumeSlide(.music)
        #expect(store.displayedVolume(of: .music) == 160)
        try await attendre("valeur finale partie") { volumes().last == .int(160) }
        #expect(volumes() == [.int(1), .int(100), .int(150), .int(160)])
        try await attendre("valeur locale effacée") { store.slidingValue(.volume(.music)) == nil }
        #expect(store.slidingValues.isEmpty)
        #expect(store.displayedVolume(of: .music) == 89)
        #expect(store.lastError == nil)

        // Curseur quelconque : identifiant libre et commande au choix.
        store.slide("gain", to: 30, sending: .setMicrophoneGain(.condenser, 30))
        #expect(store.slidingValue("gain") == 30)
        store.endSlide("gain")
        try await attendre("gain parti") { moteur.commandes.last == GoXLRCommand.setMicrophoneGain(.condenser, 30).jsonValue }
        try await attendre("gain effacé") { store.slidingValue("gain") == nil }
        store.endSlide("jamais glissé") // sans effet
        store.stop()
    }

    /// Un moteur lent : jamais deux commandes en route pour le même curseur.
    @Test func curseurMoteurLent() async throws {
        let moteur = FauxMoteur(etat: try fixture())
        try await moteur.demarrer()
        let store = magasin(moteur)
        store.sliderSendInterval = .milliseconds(10)
        store.start()
        try await attendre("connexion") { store.availability == .ready }
        moteur.repondre = { body in body["Command"] != nil ? [] : nil } // ne répond pas aux commandes

        for valeur in 1...20 {
            store.slideVolume(.music, to: UInt8(valeur))
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(moteur.commandes.count == 1)
        #expect(store.displayedVolume(of: .music) == 20)
        store.stop()
    }
}

@Suite("Tolérance et sûreté")
@MainActor
struct ToleranceTests {
    /// Point 2 : une variante d'énumération inconnue ne fait pas échouer le décodage ; elle est signalée.
    @Test func variantesInconnuesEnValeur() throws {
        var value = try fixture()
        try value.apply(patch("""
        [{"op":"replace","path":"/mixers/MASQUE/lighting/animation/mode","value":"Etincelles"},
         {"op":"replace","path":"/mixers/MASQUE/fader_status/B/mute_state","value":"MuetFutur"},
         {"op":"replace","path":"/mixers/MASQUE/hardware/device_type","value":"Maxi"},
         {"op":"replace","path":"/mixers/MASQUE/fader_status/A/channel","value":"CanalFutur"},
         {"op":"replace","path":"/config/log_level","value":"Bavard"}]
        """))
        let (status, unknown) = try DaemonStatus.decode(reportingUnknownsFrom: value)
        let mixer = try #require(status.mixers["MASQUE"])
        #expect(mixer.lighting.animation.mode == .noAnimation)
        #expect(mixer.faderStatus[.b]?.muteState == .unmuted)
        #expect(mixer.hardware.deviceType == .unknown)
        #expect(mixer.faderStatus[.a]?.channel == ChannelName.fallback)
        #expect(status.config.logLevel == .info)
        // Le reste de l'état est lu normalement.
        #expect(mixer.volume(of: .music) == 89)
        #expect(mixer.faderStatus[.c]?.channel == .music)

        #expect(unknown.map(\.value) == ["Bavard", "CanalFutur", "MuetFutur", "Maxi", "Etincelles"])
        #expect(unknown.first == UnknownEngineValue(path: ["config", "log_level"], type: "LogLevel", value: "Bavard", replacement: "Info"))
        #expect(unknown.last?.description == "mixers/*/lighting/animation/mode : « Etincelles » inconnu (AnimationMode), lu comme « None »")
        #expect(!unknown.contains { $0.description.contains("MASQUE") })

        // Le décodage ordinaire tolère aussi, sans compte rendu.
        #expect(try value.decode(DaemonStatus.self) == status)
        // Une valeur du mauvais type reste une erreur.
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(MuteState.self, from: Data("3".utf8)) }
        #expect(try JSONDecoder().decode(MuteState.self, from: Data(#""MutedToAll""#.utf8)) == .mutedToAll)
        #expect(String(decoding: try JSONEncoder().encode(AnimationMode.noAnimation), as: UTF8.self) == #""None""#)

        // Le magasin reste lisible et dit ce qu'il n'a pas reconnu ; l'état sans inconnue efface la liste.
        let store = GoXLRStore()
        store.ingest(status: value)
        #expect(!store.stateIsUnreadable)
        #expect(store.lastError == nil)
        #expect(store.mixer?.lighting.animation.mode == .noAnimation)
        #expect(store.unknownValues.count == 5)
        #expect(!store.unknownValues.contains { $0.contains("MASQUE") })
        store.ingest(status: try fixture())
        #expect(store.unknownValues.isEmpty)
    }

    @Test func etatSansInconnue() throws {
        let (status, unknown) = try DaemonStatus.decode(reportingUnknownsFrom: fixture())
        #expect(unknown.isEmpty)
        #expect(status == (try fixture().decode(DaemonStatus.self)))
    }

    /// Point 6 : `init(uncheckedIndex:)` ne peut plus fabriquer une position hors de la table.
    @Test func positionHorsTableRamenee() {
        #expect(CompressorRatio(uncheckedIndex: 200).index == 14)
        #expect(CompressorRatio(uncheckedIndex: 200).ratio == 64)
        #expect(CompressorRatio(uncheckedIndex: 15) == CompressorRatio(uncheckedIndex: 14))
        #expect(CompressorRatio(uncheckedIndex: 8).ratio == 3.2)
        #expect(CompressorAttackTime(uncheckedIndex: 255).milliseconds == 40)
        #expect(CompressorReleaseTime(uncheckedIndex: 20).milliseconds == 3000)
        #expect(GateTimes(uncheckedIndex: 46).milliseconds == 2000)
        #expect(GateTimes(uncheckedIndex: 0).milliseconds == 10)
        #expect(GateTimes.clampedIndex(255) == 45)
        #expect(GateTimes.clampedIndex(45) == 45)
        // La commande encodée reste dans la table que le moteur accepte.
        #expect(GoXLRCommand.setGateAttack(GateTimes(uncheckedIndex: 255)).jsonValue == .object(["SetGateAttack": .int(45)]))
        // Le chemin vérifié refuse toujours.
        #expect(GateTimes(index: 46) == nil)
    }

    /// Point 9 : la fixture ne porte ni nom de compte, ni vraie date de fabrication, ni numéro de série.
    @Test func fixtureAnonyme() throws {
        let url = try #require(Bundle.module.url(forResource: "etat-mini", withExtension: "json", subdirectory: "Fixtures"))
        let text = try String(contentsOf: url, encoding: .utf8)
        let status = try fixture().decode(DaemonStatus.self)
        let chemins = [status.paths.profileDirectory, status.paths.micProfileDirectory, status.paths.samplesDirectory,
                       status.paths.presetsDirectory, status.paths.iconsDirectory, status.paths.logsDirectory]
        #expect(chemins.allSatisfy { $0.hasPrefix("/Users/utilisateur/Library/Application Support/") })
        #expect(text.components(separatedBy: "/Users/").count - 1 == text.components(separatedBy: "/Users/utilisateur/").count - 1)
        #expect(!text.contains("/Users/\(NSUserName())/"))
        #expect(Array(status.mixers.keys) == ["MASQUE"])
        #expect(status.mixers["MASQUE"]?.hardware.manufacturedDate == "2000-01-01")
    }
}
