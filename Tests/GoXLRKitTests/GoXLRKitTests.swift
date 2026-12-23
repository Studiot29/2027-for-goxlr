import Foundation
import Testing
@testable import GoXLRKit

/// État réel capturé sur le moteur (GoXLR Mini, firmware 1.2.1.49), numéro de série masqué.
func fixture() throws -> JSONValue {
    let url = try #require(Bundle.module.url(forResource: "etat-mini", withExtension: "json", subdirectory: "Fixtures"))
    return try JSONValue(data: Data(contentsOf: url))
}

func json(_ text: String) throws -> JSONValue {
    try JSONValue(text: text)
}

func patch(_ text: String) throws -> [JSONPatchOperation] {
    try JSONPatchOperation.list(from: json(text))
}

// MARK: - Décodage de l'état

@Suite("Décodage de l'état réel")
struct DecodageTests {
    @Test func appareilEtVersions() throws {
        let status = try fixture().decode(DaemonStatus.self)
        #expect(status.config.daemonVersion == "1.2.4")
        #expect(status.config.driverInterface.interface == .libusb)
        #expect(status.config.latestFirmware?[.mini]??.version == VersionNumber(1, 2, 1, 49))
        #expect(status.mixers.count == 1)

        let mixer = try #require(status.mixers["MASQUE"])
        #expect(mixer.hardware.serialNumber == "MASQUE")
        #expect(mixer.hardware.deviceType == .mini)
        #expect(mixer.hardware.colourWay == .black)
        #expect(mixer.hardware.usbDevice.productName == "GoXLRMini")
        #expect(mixer.hardware.versions.firmware == VersionNumber(1, 2, 1, 49))
        #expect(mixer.hardware.versions.firmware.description == "1.2.1.49")
        #expect(mixer.effects == nil)
        #expect(mixer.sampler == nil)
    }

    @Test func fadersVolumesEtMutes() throws {
        let mixer = try #require(try fixture().decode(DaemonStatus.self).mixers["MASQUE"])
        #expect(mixer.faderStatus.ordered.map(\.key) == [.a, .b, .c, .d])
        #expect(mixer.faderStatus.ordered.map(\.value.channel) == [.mic, .chat, .music, .system])
        #expect(mixer.faderStatus[.a]?.muteType == .all)
        #expect(mixer.faderStatus[.a]?.muteState == .unmuted)
        #expect(mixer.levels.volumes.storage.count == ChannelName.allCases.count)
        #expect(mixer.volume(of: .mic) == 254)
        #expect(mixer.volume(of: .music) == 89)
        #expect(mixer.levels.bleep == -20)
        #expect(mixer.levels.deess == 0)
        #expect(mixer.levels.submixSupported)
        #expect(mixer.levels.submix == nil)
        #expect(mixer.levels.outputMonitor == .headphones)
        #expect(mixer.coughButton.isToggle == false)
        #expect(mixer.coughButton.state == .unmuted)
        #expect(mixer.buttonDown.storage.count == Button.allCases.count)
    }

    @Test func routage() throws {
        let mixer = try #require(try fixture().decode(DaemonStatus.self).mixers["MASQUE"])
        #expect(mixer.router.storage.count == InputDevice.allCases.count)
        #expect(mixer.isRouted(.microphone, to: .broadcastMix))
        #expect(!mixer.isRouted(.microphone, to: .headphones))
        #expect(!mixer.isRouted(.chat, to: .chatMic))
        #expect(mixer.isRouted(.system, to: .lineOut))
    }

    @Test func micro() throws {
        let mic = try #require(try fixture().decode(DaemonStatus.self).mixers["MASQUE"]).micStatus
        #expect(mic.micType == .condenser)
        #expect(mic.micGains[.dynamic] == 52)
        #expect(mic.activeGain == 30)
        #expect(mic.noiseGate.threshold == -50)
        #expect(mic.noiseGate.enabled)
        #expect(mic.noiseGate.attenuation == 51)
        #expect(mic.noiseGate.attack.milliseconds == 10)
        #expect(mic.noiseGate.release.milliseconds == 200)
        #expect(mic.compressor.threshold == -15)
        #expect(mic.compressor.ratio.ratio == 3.2)
        #expect(mic.compressor.attack.milliseconds == 2)
        #expect(mic.compressor.release.milliseconds == 100)
        #expect(mic.compressor.makeupGain == 5)
        #expect(mic.equaliserMini.gain[.equalizer90Hz] == -9)
        #expect(mic.equaliserMini.frequency[.equalizer250Hz] == 120)
        #expect(mic.equaliserMini.frequency.storage.count == 6)
        #expect(mic.equaliser.frequency[.equalizer31Hz] == 31.5)
    }

    @Test func eclairageProfilsEtReglages() throws {
        let status = try fixture().decode(DaemonStatus.self)
        let mixer = try #require(status.mixers["MASQUE"])
        #expect(mixer.lighting.buttons[.bleep]?.offStyle == .dimmedColour2)
        #expect(mixer.lighting.buttons[.bleep]?.colours == TwoColours(colourOne: "00FF08", colourTwo: "4000FF"))
        #expect(mixer.lighting.faders[.a]?.style == .twoColour)
        #expect(mixer.lighting.simple[.accent]?.colourOne == "4000FF")
        #expect(mixer.lighting.animation.mode == .noAnimation)
        #expect(mixer.profileName == "GoXLRmini + Pod MIC")
        #expect(mixer.micProfileName == "Rode PODMIC")
        #expect(status.files.profiles.contains("Default"))
        #expect(status.files.micProfiles.contains("Default"))
        #expect(mixer.settings.muteHoldDuration == 500)
        #expect(mixer.settings.vcMuteAlsoMuteCm)
        #expect(mixer.settings.lockFaders == false)
        #expect(mixer.settings.vodMode == .routable)
        #expect(mixer.settings.display.gate == .advanced)
    }

    @Test func champsEtClesInconnusIgnores() throws {
        var value = try fixture()
        try value.apply(patch("""
        [{"op":"add","path":"/champ_futur","value":{"x":1}},
         {"op":"add","path":"/mixers/MASQUE/reglage_futur","value":true},
         {"op":"add","path":"/mixers/MASQUE/levels/volumes/CanalFutur","value":12},
         {"op":"add","path":"/mixers/MASQUE/router/EntreeFuture","value":{"Headphones":true}}]
        """))
        let mixer = try #require(try value.decode(DaemonStatus.self).mixers["MASQUE"])
        #expect(mixer.levels.volumes.storage.count == ChannelName.allCases.count)
        #expect(mixer.router.storage.count == InputDevice.allCases.count)
    }

    @Test func allerRetourDuModele() throws {
        let status = try fixture().decode(DaemonStatus.self)
        let again = try JSONDecoder().decode(DaemonStatus.self, from: JSONEncoder().encode(status))
        #expect(again == status)
    }

    /// Le modèle ré-encodé redonne l'état d'origine, champ par champ : aucun champ perdu ni renommé.
    /// Seule différence admise : un `null` de l'état d'origine peut être absent une fois ré-encodé.
    @Test func aucunChampPerdu() throws {
        let original = try fixture()
        let encoded = try JSONValue(data: JSONEncoder().encode(original.decode(DaemonStatus.self)))
        func differences(_ a: JSONValue, _ b: JSONValue, at path: String) -> [String] {
            if a == b { return [] }
            if let x = a.objectValue, let y = b.objectValue {
                return Set(x.keys).union(y.keys).sorted().flatMap { key -> [String] in
                    switch (x[key], y[key]) {
                    case let (l?, r?): return differences(l, r, at: "\(path)/\(key)")
                    case (.null?, nil): return []
                    default: return ["\(path)/\(key)"]
                    }
                }
            }
            return [path]
        }
        #expect(differences(original, encoded, at: "") == [])
    }
}

// MARK: - JSON et JSON Patch

@Suite("JSON Patch (RFC 6902)")
struct JSONPatchTests {
    @Test func lectureEtEcritureJSON() throws {
        let value = try json(#"{"b":[1,2.5,true,null,"é\"\n"],"a":{"n":-3,"f":30.0}}"#)
        #expect(value["a"]?["n"] == .int(-3))
        #expect(value["b"]?[2] == .bool(true))
        #expect(value["b"]?[0] == .int(1))
        #expect(value.serialized() == #"{"a":{"f":30.0,"n":-3},"b":[1,2.5,true,null,"é\"\n"]}"#)
        #expect(try json(value.serialized()) == value)
        #expect(JSONValue.int(30) == JSONValue.double(30))
        #expect(JSONValue.bool(true) != JSONValue.int(1))
    }

    @Test func pointeurs() throws {
        #expect(try JSONPointer("").tokens == [])
        #expect(try JSONPointer("/a~1b/m~0n/0").tokens == ["a/b", "m~n", "0"])
        #expect(try JSONPointer("/a~1b/m~0n").description == "/a~1b/m~0n")
        #expect(try JSONPointer("/").tokens == [""])
        #expect(throws: JSONPatchError.self) { try JSONPointer("a/b") }
        // « ~01 » vaut « ~1 » (et pas « / ») : l'ordre de décodage compte.
        #expect(try JSONPointer("/~01/~10").tokens == ["~1", "/0"])
        // Un « / » suivi d'un accent combinant reste un séparateur (découpage par scalaires).
        #expect(try JSONPointer("/a/\u{301}x").tokens == ["a", "\u{301}x"])
        #expect(try JSONPointer("/\u{301}x").tokens == ["\u{301}x"])
        #expect(try JSONPointer("/a~1\u{301}").tokens == ["a/\u{301}"])
        #expect(JSONPointer(tokens: ["a/\u{301}", "~\u{301}"]).description == "/a~1\u{301}/~0\u{301}")
        #expect(try JSONPointer(JSONPointer(tokens: ["a/\u{301}", "~\u{301}", ""]).description).tokens == ["a/\u{301}", "~\u{301}", ""])
    }

    @Test func add() throws {
        let doc = try json(#"{"a":{"b":1},"l":[1,2,3]}"#)
        #expect(try doc.applying(patch(#"[{"op":"add","path":"/a/c","value":[1]}]"#)) == json(#"{"a":{"b":1,"c":[1]},"l":[1,2,3]}"#))
        #expect(try doc.applying(patch(#"[{"op":"add","path":"/a/b","value":2}]"#)) == json(#"{"a":{"b":2},"l":[1,2,3]}"#))
        #expect(try doc.applying(patch(#"[{"op":"add","path":"/l/1","value":9}]"#)) == json(#"{"a":{"b":1},"l":[1,9,2,3]}"#))
        #expect(try doc.applying(patch(#"[{"op":"add","path":"/l/3","value":9}]"#)) == json(#"{"a":{"b":1},"l":[1,2,3,9]}"#))
        #expect(try doc.applying(patch(#"[{"op":"add","path":"/l/-","value":9}]"#)) == json(#"{"a":{"b":1},"l":[1,2,3,9]}"#))
        #expect(try doc.applying(patch(#"[{"op":"add","path":"","value":7}]"#)) == .int(7))
        #expect(throws: JSONPatchError.self) { try doc.applying(patch(#"[{"op":"add","path":"/l/4","value":9}]"#)) }
        #expect(throws: JSONPatchError.self) { try doc.applying(patch(#"[{"op":"add","path":"/l/01","value":9}]"#)) }
        #expect(throws: JSONPatchError.self) { try doc.applying(patch(#"[{"op":"add","path":"/x/y","value":9}]"#)) }
    }

    @Test func removeEtReplace() throws {
        let doc = try json(#"{"a":{"b":1,"c":null},"l":[1,2,3]}"#)
        #expect(try doc.applying(patch(#"[{"op":"remove","path":"/a/b"}]"#)) == json(#"{"a":{"c":null},"l":[1,2,3]}"#))
        #expect(try doc.applying(patch(#"[{"op":"remove","path":"/l/0"}]"#)) == json(#"{"a":{"b":1,"c":null},"l":[2,3]}"#))
        #expect(try doc.applying(patch(#"[{"op":"replace","path":"/a/c","value":"x"}]"#)) == json(#"{"a":{"b":1,"c":"x"},"l":[1,2,3]}"#))
        #expect(try doc.applying(patch(#"[{"op":"replace","path":"/l/2","value":{"k":0}}]"#)) == json(#"{"a":{"b":1,"c":null},"l":[1,2,{"k":0}]}"#))
        #expect(throws: JSONPatchError.self) { try doc.applying(patch(#"[{"op":"remove","path":"/a/z"}]"#)) }
        #expect(throws: JSONPatchError.self) { try doc.applying(patch(#"[{"op":"remove","path":"/l/-"}]"#)) }
        #expect(throws: JSONPatchError.self) { try doc.applying(patch(#"[{"op":"replace","path":"/a/z","value":1}]"#)) }
        #expect(throws: JSONPatchError.self) { try doc.applying(patch(#"[{"op":"replace","path":"/l/3","value":1}]"#)) }
    }

    @Test func moveCopyEtTest() throws {
        let doc = try json(#"{"a":{"b":1},"l":[1,2,3]}"#)
        #expect(try doc.applying(patch(#"[{"op":"move","from":"/a/b","path":"/l/0"}]"#)) == json(#"{"a":{},"l":[1,1,2,3]}"#))
        #expect(try doc.applying(patch(#"[{"op":"move","from":"/l/0","path":"/l/2"}]"#)) == json(#"{"a":{"b":1},"l":[2,3,1]}"#))
        #expect(try doc.applying(patch(#"[{"op":"copy","from":"/l","path":"/a/l"}]"#)) == json(#"{"a":{"b":1,"l":[1,2,3]},"l":[1,2,3]}"#))
        #expect(try doc.applying(patch(#"[{"op":"test","path":"/a/b","value":1.0},{"op":"test","path":"/l","value":[1,2,3]}]"#)) == doc)
        #expect(throws: JSONPatchError.testFailed("/a/b")) { try doc.applying(patch(#"[{"op":"test","path":"/a/b","value":2}]"#)) }
        #expect(throws: JSONPatchError.self) { try doc.applying(patch(#"[{"op":"move","from":"/a","path":"/a/b/c"}]"#)) }
        #expect(throws: JSONPatchError.self) { try doc.applying(patch(#"[{"op":"copy","from":"/zz","path":"/a/l"}]"#)) }
        #expect(throws: JSONPatchError.self) { try patch(#"[{"op":"frobnicate","path":"/a"}]"#) }
        #expect(throws: JSONPatchError.self) { try patch(#"[{"op":"add","path":"/a"}]"#) }
    }

    @Test func patchAtomique() throws {
        var doc = try json(#"{"a":1}"#)
        #expect(throws: JSONPatchError.self) {
            try doc.apply(patch(#"[{"op":"replace","path":"/a","value":2},{"op":"remove","path":"/zz"}]"#))
        }
        #expect(doc == (try json(#"{"a":1}"#)))
    }

    @Test func messagesDuMoteur() throws {
        // Forme exacte d'un événement poussé par le moteur, avec son identifiant u64::MAX.
        let event = try json(#"{"id":18446744073709551615,"data":{"Patch":[{"op":"replace","path":"/mixers/MASQUE/levels/volumes/Music","value":90}]}}"#)
        #expect(event["id"]?.intValue == nil)
        let response = try DaemonResponse(json: #require(event["data"]))
        #expect(response == .patch([.replace(path: JSONPointer(tokens: ["mixers", "MASQUE", "levels", "volumes", "Music"]), value: .int(90))]))

        #expect(try DaemonResponse(json: json(#""Ok""#)) == .ok)
        #expect(try DaemonResponse(json: json(#"{"Error":"non"}"#)) == .error("non"))
        #expect(try DaemonResponse(json: json(#"{"MicLevel":0.25}"#)) == .micLevel(0.25))
        #expect(try DaemonResponse(json: json(#"{"Status":{"a":1}}"#)) == .status(json(#"{"a":1}"#)))
        #expect(throws: GoXLRError.self) { try DaemonResponse(json: json(#"{"Autre":1}"#)) }
    }
}

// MARK: - Magasin

@Suite("Magasin : état et patchs")
@MainActor
struct MagasinTests {
    @Test func patchsAppliquesALEtatType() throws {
        let store = GoXLRStore()
        #expect(store.availability == .engineUnreachable)
        store.ingest(status: try fixture())
        #expect(store.serial == "MASQUE")
        #expect(store.mixer?.volume(of: .music) == 89)
        #expect(store.capabilities?.isMini == true)

        #expect(store.ingest(patch: try patch("""
        [{"op":"replace","path":"/mixers/MASQUE/levels/volumes/Music","value":200},
         {"op":"replace","path":"/mixers/MASQUE/fader_status/A/mute_state","value":"MutedToX"},
         {"op":"replace","path":"/mixers/MASQUE/lighting/buttons/Bleep/colours/colour_one","value":"00FF09"}]
        """)))
        #expect(store.mixer?.volume(of: .music) == 200)
        #expect(store.mixer?.faderStatus[.a]?.muteState == .mutedToX)
        #expect(store.mixer?.lighting.buttons[.bleep]?.colours.colourOne == "00FF09")
        #expect(store.patchCount == 1)

        // Un patch inapplicable ne change rien et demande une relecture.
        #expect(!store.ingest(patch: try patch(#"[{"op":"remove","path":"/mixers/ABSENT"}]"#)))
        #expect(store.mixer?.volume(of: .music) == 200)
    }

    @Test func appareilDebrancheEtRebranche() throws {
        let store = GoXLRStore()
        let full = try fixture()
        store.ingest(status: full)
        #expect(store.ingest(patch: try patch(#"[{"op":"remove","path":"/mixers/MASQUE"}]"#)))
        #expect(store.mixer == nil)
        #expect(store.serial == nil)

        let mixer = try #require(full["mixers"]?["MASQUE"])
        #expect(store.ingest(patch: [.add(path: try JSONPointer("/mixers/MASQUE"), value: mixer)]))
        #expect(store.mixer?.profileName == "GoXLRmini + Pod MIC")
    }

    @Test func commandeRefuseeAvantEnvoi() async throws {
        let store = GoXLRStore()
        await #expect(throws: GoXLRError.noDevice) { try await store.send(.setVolume(.mic, 10)) }
        store.ingest(status: try fixture())
        // Le refus doit venir du contrôle local (`unavailable`), pas d'une réponse du réseau.
        do {
            try await store.send(.setRouter(.game, .streamMix2, true))
            Issue.record("la commande aurait dû être refusée avant l'envoi")
        } catch let GoXLRError.unavailable(reason) {
            #expect(reason.contains("1.3.0.0"))
        } catch {
            Issue.record("refus attendu avant l'envoi, reçu : \(error)")
        }
    }

    @Test func etatIllisiblePuisRelu() throws {
        let store = GoXLRStore()
        store.ingest(status: try fixture())
        #expect(store.lastError == nil)
        // Un état que le modèle ne sait pas lire : l'alerte s'affiche, le dernier état lu reste.
        store.ingest(status: try json(#"{"illisible":true}"#))
        #expect(store.lastError?.contains("illisible") == true)
        #expect(store.mixer?.volume(of: .music) == 89)
        // Dès qu'un état se relit sans faute, l'alerte disparaît toute seule.
        store.ingest(status: try fixture())
        #expect(store.lastError == nil)
    }

    @Test func fermetureAvecSaRaison() async {
        // Sans réseau : une connexion jamais ouverte, fermée avec une raison précise.
        let socket = DaemonSocket(endpoint: DaemonEndpoint(host: "127.0.0.1", port: 9))
        await socket.close(reason: "essai")
        var reasons: [String] = []
        for await event in socket.events {
            if case let .closed(reason) = event { reasons.append(reason) }
        }
        #expect(reasons == ["essai"])
        await #expect(throws: GoXLRError.notConnected) { try await socket.request(.ping) }
    }
}

// MARK: - Commandes

/// Variantes de `GoXLRCommand` lues dans la source du moteur : nom → nombre de champs.
func engineVariants() throws -> [String: Int]? {
    var root = URL(fileURLWithPath: #filePath)
    for _ in 0..<4 { root.deleteLastPathComponent() }
    let source = root.appendingPathComponent("vendor/goxlr-utility/ipc/src/lib.rs")
    guard let text = try? String(contentsOf: source, encoding: .utf8),
          let start = text.range(of: "pub enum GoXLRCommand {") else { return nil }
    var variants: [String: Int] = [:]
    for line in text[start.upperBound...].split(separator: "\n") {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed == "}" { break }
        guard let open = trimmed.firstIndex(of: "("), trimmed.hasSuffix("),") else { continue }
        let name = String(trimmed[..<open])
        let fields = trimmed[trimmed.index(after: open)...].dropLast(2)
        // Les virgules à l'intérieur de `Vec<…>` ou `Option<…>` ne séparent pas des champs.
        var depth = 0
        var count = fields.trimmingCharacters(in: .whitespaces).isEmpty ? 0 : 1
        for character in fields {
            if character == "<" { depth += 1 }
            if character == ">" { depth -= 1 }
            if character == ",", depth == 0 { count += 1 }
        }
        variants[name] = count
    }
    return variants
}

@Suite("Commandes au format du moteur")
struct CommandesTests {
    @Test func encodageSerde() throws {
        func expect(_ command: GoXLRCommand, _ text: String, line: Int = #line) throws {
            #expect(command.jsonValue == (try json(text)), "ligne \(line)")
            // Le chemin Encodable donne la même chose.
            #expect(try JSONValue(data: JSONEncoder().encode(command)) == (try json(text)), "ligne \(line)")
        }
        try expect(.setVolume(.mic, 200), #"{"SetVolume":["Mic",200]}"#)
        try expect(.setFader(.a, .lineIn), #"{"SetFader":["A","LineIn"]}"#)
        try expect(.setFaderMuteState(.d, .mutedToAll), #"{"SetFaderMuteState":["D","MutedToAll"]}"#)
        try expect(.setFaderMuteFunction(.b, .toVoiceChat), #"{"SetFaderMuteFunction":["B","ToVoiceChat"]}"#)
        try expect(.setRouter(.microphone, .broadcastMix, false), #"{"SetRouter":["Microphone","BroadcastMix",false]}"#)
        try expect(.setCoughIsHold(true), #"{"SetCoughIsHold":true}"#)
        try expect(.setSwearButtonVolume(-20), #"{"SetSwearButtonVolume":-20}"#)
        try expect(.setMicrophoneType(.condenser), #"{"SetMicrophoneType":"Condenser"}"#)
        try expect(.setMicrophoneGain(.jack, 30), #"{"SetMicrophoneGain":["Jack",30]}"#)
        try expect(.setEqMiniGain(.equalizer1KHz, -9), #"{"SetEqMiniGain":["Equalizer1KHz",-9]}"#)
        try expect(.setEqMiniFreq(.equalizer3KHz, 2600), #"{"SetEqMiniFreq":["Equalizer3KHz",2600.0]}"#)
        // Les valeurs à table voyagent par leur position (serde_repr).
        try expect(.setCompressorRatio(CompressorRatio(nearest: 3.2)), #"{"SetCompressorRatio":8}"#)
        try expect(.setCompressorAttack(CompressorAttackTime(nearest: 2)), #"{"SetCompressorAttack":1}"#)
        try expect(.setCompressorReleaseTime(CompressorReleaseTime(nearest: 100)), #"{"SetCompressorReleaseTime":9}"#)
        try expect(.setGateAttack(GateTimes(nearest: 10)), #"{"SetGateAttack":0}"#)
        try expect(.setGateRelease(GateTimes(nearest: 200)), #"{"SetGateRelease":19}"#)
        try expect(.setGateActive(false), #"{"SetGateActive":false}"#)
        try expect(.setDeeser(40), #"{"SetDeeser":40}"#)
        try expect(.setElementDisplayMode(.eqFineTune, .simple), #"{"SetElementDisplayMode":["EqFineTune","Simple"]}"#)
        try expect(.setAnimationMode(.noAnimation), #"{"SetAnimationMode":"None"}"#)
        try expect(.setButtonColours(.bleep, "00FF08", "4000FF"), #"{"SetButtonColours":["Bleep","00FF08","4000FF"]}"#)
        try expect(.setButtonColours(.bleep, "00FF08", nil), #"{"SetButtonColours":["Bleep","00FF08",null]}"#)
        try expect(.setButtonGroupColours(.faderMute, "FFFFFF", nil), #"{"SetButtonGroupColours":["FaderMute","FFFFFF",null]}"#)
        try expect(.setAllFaderColours("000000", "4000FF"), #"{"SetAllFaderColours":["000000","4000FF"]}"#)
        try expect(.setSimpleColour(.global, "4000FF"), #"{"SetSimpleColour":["Global","4000FF"]}"#)
        try expect(.loadProfile("Default", true), #"{"LoadProfile":["Default",true]}"#)
        try expect(.saveProfile, #"{"SaveProfile":[]}"#)
        try expect(.saveMicProfile, #"{"SaveMicProfile":[]}"#)
        try expect(.reloadSettings, #"{"ReloadSettings":[]}"#)
        try expect(.saveProfileAs("Nouveau"), #"{"SaveProfileAs":"Nouveau"}"#)
        try expect(.setSleepCommands([.setVolume(.mic, 0), .saveProfile]), #"{"SetSleepCommands":[{"SetVolume":["Mic",0]},{"SaveProfile":[]}]}"#)
        try expect(.setSubMixOutputMix(.lineOut, .b), #"{"SetSubMixOutputMix":["LineOut","B"]}"#)
        try expect(.setVodMode(.streamNoMusic), #"{"SetVodMode":"StreamNoMusic"}"#)
        try expect(.setMonitorMix(.broadcastMix), #"{"SetMonitorMix":"BroadcastMix"}"#)
    }

    @Test func requetes() throws {
        #expect(DaemonRequest.ping.jsonValue == .string("Ping"))
        #expect(DaemonRequest.getStatus.jsonValue.serialized() == #""GetStatus""#)
        #expect(DaemonRequest.getMicLevel(serial: "S1").jsonValue == (try json(#"{"GetMicLevel":"S1"}"#)))
        #expect(DaemonRequest.command(serial: "S1", .setVolume(.chat, 7)).jsonValue == (try json(#"{"Command":["S1",{"SetVolume":["Chat",7]}]}"#)))
    }

    /// Chaque exemple porte un nom de variante qui existe dans la source du moteur, avec le même
    /// nombre de champs, donc la même forme serde.
    @Test func comparaisonAvecLaSourceDuMoteur() throws {
        let variants = try #require(try engineVariants(), "source du moteur introuvable dans vendor/")
        #expect(variants.count > 100)
        var seen = Set<String>()
        for command in GoXLRCommand.examples {
            let object = try #require(command.jsonValue.objectValue)
            #expect(object.count == 1)
            let (name, payload) = try #require(object.first)
            seen.insert(name)
            let arity = try #require(variants[name], "variante absente du moteur : \(name)")
            switch arity {
            case 0: #expect(payload == .array([]), "\(name)")
            case 1: break // un seul champ : la valeur seule (qui peut être une liste, cf. SetSleepCommands)
            default: #expect(payload.arrayValue?.count == arity, "\(name)")
            }
        }
        // Toute la liste « oui / firmware » de la Mini est couverte (62 variantes, une par cas de GoXLRCommand).
        #expect(seen.count == 62)
        #expect(seen.isSubset(of: Set(variants.keys)))
    }

    /// Chaque champ de chaque exemple a le type que la source Rust déclare, dans le même ordre :
    /// une énumération porte un nom de variante de CETTE énumération, un entier est un entier, etc.
    @Test func typesDesChampsContreLaSourceDuMoteur() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        let ipc = try String(contentsOf: root.appendingPathComponent("vendor/goxlr-utility/ipc/src/lib.rs"), encoding: .utf8)
        let types = try String(contentsOf: root.appendingPathComponent("vendor/goxlr-utility/types/src/lib.rs"), encoding: .utf8)

        func variants(of name: String) -> Set<String>? {
            guard let start = types.range(of: "pub enum \(name) {") else { return nil }
            let body = types[start.upperBound...].prefix { $0 != "}" }
            return Set(body.split(separator: "\n").compactMap { line -> String? in
                let item = line.trimmingCharacters(in: .whitespaces)
                guard item.hasSuffix(","), !item.hasPrefix("//"), !item.hasPrefix("#") else { return nil }
                return String(item.dropLast().prefix { $0 != " " && $0 != "=" })
            })
        }
        func signature(of name: String) throws -> [String] {
            let start = try #require(ipc.range(of: "\n    \(name)("), "variante absente du moteur : \(name)")
            let fields = ipc[start.upperBound...].prefix { $0 != "\n" }.dropLast(2)
            var parts: [String] = [], depth = 0, current = ""
            for character in fields {
                if character == "<" { depth += 1 }
                if character == ">" { depth -= 1 }
                if character == ",", depth == 0 { parts.append(current); current = "" } else { current.append(character) }
            }
            if !current.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(current) }
            return parts.map { $0.trimmingCharacters(in: .whitespaces) }
        }
        let positions = ["GateTimes": GateTimes.count, "CompressorRatio": CompressorRatio.count,
                         "CompressorAttackTime": CompressorAttackTime.count, "CompressorReleaseTime": CompressorReleaseTime.count]
        func isInteger(_ value: JSONValue) -> Bool { if case .int = value { return true } else { return false } }
        func matches(_ value: JSONValue, _ type: String) -> Bool {
            switch type {
            case "bool": return value.boolValue != nil
            case "u8", "u16", "u32", "i8", "usize": return isInteger(value)
            case "f32": return value.doubleValue != nil
            case "String": return value.stringValue != nil
            case "Option<String>": return value == .null || value.stringValue != nil
            case "Vec<GoXLRCommand>": return value.arrayValue != nil
            default:
                if let count = positions[type] { return isInteger(value) && (0..<Int64(count)).contains(value.intValue ?? -1) }
                guard let names = variants(of: type), let text = value.stringValue else { return false }
                return names.contains(text)
            }
        }
        var checked = 0
        for command in GoXLRCommand.examples {
            let (name, payload) = try #require(command.jsonValue.objectValue?.first)
            let fields = try signature(of: name)
            let values = fields.count == 1 ? [payload] : try #require(payload.arrayValue)
            #expect(values.count == fields.count, "\(name)")
            for (value, type) in zip(values, fields) {
                #expect(matches(value, type), "\(name) : \(value.serialized()) n'est pas un \(type)")
                checked += 1
            }
        }
        #expect(checked > 80)
        // Le contrôle sait refuser : deux champs inversés ne passent pas.
        #expect(!matches(.string("Mic"), "FaderName"))
        #expect(!matches(.string("A"), "u8"))
        #expect(!matches(.int(46), "GateTimes"))
    }

    @Test func aucuneCommandeDeFirmwareNiReserveeALaGrande() throws {
        let names = Set(GoXLRCommand.examples.map(\.name))
        #expect(!names.contains { $0.localizedCaseInsensitiveContains("firmware") })
        for forbidden in ["SetLockFaders", "SetEqGain", "SetEqFreq", "SetReverbAmount", "AddSample", "SetScribbleText", "SetEncoderColour"] {
            #expect(!names.contains(forbidden))
        }
        let requests: [DaemonRequest] = [.ping, .getStatus, .getMicLevel(serial: "x"), .command(serial: "x", .saveProfile)]
        #expect(!requests.contains { $0.jsonValue.serialized().localizedCaseInsensitiveContains("firmware") })
    }
}

// MARK: - Conversions

@Suite("Positions de liste → vraies valeurs")
struct ConversionsTests {
    @Test func compresseur() {
        #expect(CompressorRatio.count == 15)
        #expect(CompressorRatio(index: 8)?.ratio == 3.2)
        #expect(CompressorRatio(index: 0)?.ratio == 1.0)
        #expect(CompressorRatio(index: 14)?.ratio == 64)
        #expect(CompressorRatio(index: 15) == nil)
        #expect(CompressorRatio(index: -1) == nil)
        #expect(CompressorAttackTime.count == 20)
        #expect(CompressorAttackTime(index: 1)?.milliseconds == 2)
        #expect(CompressorAttackTime(index: 19)?.milliseconds == 40)
        #expect(CompressorReleaseTime.count == 20)
        #expect(CompressorReleaseTime(index: 9)?.milliseconds == 100)
        #expect(CompressorReleaseTime(index: 19)?.milliseconds == 3000)
        #expect(CompressorRatio(nearest: 3.0).index == 8)
        #expect(CompressorRatio(nearest: 1000).index == 14)
        #expect(CompressorRatio.allValues.map(\.index) == Array(0...14))
    }

    @Test func gate() {
        #expect(GateTimes.count == 46)
        #expect(GateTimes(index: 0)?.milliseconds == 10)
        #expect(GateTimes(index: 19)?.milliseconds == 200)
        #expect(GateTimes(index: 20)?.milliseconds == 250)
        #expect(GateTimes(index: 35)?.milliseconds == 1000)
        #expect(GateTimes(index: 36)?.milliseconds == 1100)
        #expect(GateTimes(index: 45)?.milliseconds == 2000)
        #expect(GateTimes(index: 46) == nil)
        #expect(GateTimes(nearest: 260).milliseconds == 250)
    }

    @Test func decodageParPosition() throws {
        #expect(try JSONDecoder().decode(CompressorRatio.self, from: Data("8".utf8)).ratio == 3.2)
        #expect(String(decoding: try JSONEncoder().encode(GateTimes(nearest: 200)), as: UTF8.self) == "19")
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(CompressorRatio.self, from: Data("15".utf8)) }
    }

    /// Les tables suivent l'ordre des énumérations Rust : le nom de chaque variante porte sa valeur.
    @Test func tablesComparesALaSourceDuMoteur() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        let text = try String(contentsOf: root.appendingPathComponent("vendor/goxlr-utility/types/src/lib.rs"), encoding: .utf8)

        func values(of name: String, prefix: String, suffix: String) throws -> [Double] {
            let start = try #require(text.range(of: "pub enum \(name) {"))
            let body = text[start.upperBound...].prefix { $0 != "}" }
            return body.split(separator: "\n").compactMap { line -> Double? in
                let item = line.trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
                guard item.hasPrefix(prefix), item.hasSuffix(suffix) else { return nil }
                return Double(item.dropFirst(prefix.count).dropLast(suffix.count).replacingOccurrences(of: "_", with: "."))
            }
        }
        #expect(try values(of: "CompressorRatio", prefix: "Ratio", suffix: "") == CompressorRatio.table)
        #expect(try values(of: "GateTimes", prefix: "Gate", suffix: "ms") == GateTimes.table)
        #expect(try values(of: "CompressorAttackTime", prefix: "Comp", suffix: "ms") == CompressorAttackTime.table)
        #expect(try values(of: "CompressorReleaseTime", prefix: "Comp", suffix: "ms") == CompressorReleaseTime.table)
    }

    @Test func egaliseur() {
        #expect(MiniEqFrequencies.equalizer90Hz.frequencyRange == 30...90)
        #expect(MiniEqFrequencies.equalizer8KHz.frequencyRange == 5100...18000)
        #expect(MiniEqFrequencies.allCases.map(\.nominalFrequency) == [90, 250, 500, 1000, 3000, 8000])
        // Échelle de la grande GoXLR : 24 pas par octave depuis 20 Hz.
        #expect(EqualiserFrequencyScale.position(forFrequency: 20) == 0)
        #expect(EqualiserFrequencyScale.position(forFrequency: 40) == 24)
        #expect(EqualiserFrequencyScale.position(forFrequency: 31.5) == 16)
        #expect(EqualiserFrequencyScale.position(forFrequency: 1000) == 135)
        #expect(EqualiserFrequencyScale.position(forFrequency: 16000) == 231)
        #expect(EqualiserFrequencyScale.frequency(atPosition: 24) == 40)
        #expect(abs(EqualiserFrequencyScale.frequency(atPosition: 135) - 1000) < 15)
        for position in [0, 16, 100, 231] {
            #expect(EqualiserFrequencyScale.position(forFrequency: EqualiserFrequencyScale.frequency(atPosition: position)) == position)
        }
    }

    @Test func couleursEtBornes() {
        #expect(EngineColour.isValid("00FF08"))
        #expect(EngineColour.isValid("4000ff"))
        #expect(!EngineColour.isValid("#00FF08"))
        #expect(!EngineColour.isValid("00FF0"))
        #expect(!EngineColour.isValid("00FG08"))
        #expect(EngineRanges.microphoneGain == 0...72)
        #expect(EngineRanges.gateThreshold == -59...0)
        #expect(EngineRanges.compressorMakeupGain == -6...24)
    }
}

// MARK: - Capacités

@Suite("Capacités selon l'appareil")
struct CapacitesTests {
    let mini = DeviceCapabilities(deviceType: .mini, firmware: VersionNumber(1, 2, 1, 49))
    let miniRecent = DeviceCapabilities(deviceType: .mini, firmware: VersionNumber(1, 3, 0, 0))
    let full = DeviceCapabilities(deviceType: .full, firmware: VersionNumber(1, 4, 3, 110))

    @Test func ordreDesVersions() {
        #expect(VersionNumber(1, 2, 1, 49) < VersionNumber(1, 3, 0, 0))
        #expect(VersionNumber(1, 3, 0, 0) >= VersionNumber(1, 3, 0, 0))
        #expect(VersionNumber(1, 3) < VersionNumber(1, 3, 0, 0))
        #expect(VersionNumber(1, 10, 0, 0) > VersionNumber(1, 9, 9, 999))
        #expect(VersionNumber(2, 0) > VersionNumber(1, 99, 99, 99))
        #expect(VersionNumber(1, 2, 1, 49) > VersionNumber(1, 2, 1, 48))
    }

    @Test func streamMix2SurLaMini() {
        #expect(!mini.supportsStreamMix2)
        #expect(mini.firmwareNeededForStreamMix2 == VersionNumber(1, 3, 0, 0))
        #expect(!mini.outputs.contains(.streamMix2))
        #expect(mini.outputs.count == 5)
        #expect(!mini.muteFunctions.contains(.toStream2))
        #expect(!mini.muteFunctions.contains(.toStreams))
        #expect(mini.unavailabilityReason(for: .setRouter(.game, .streamMix2, true))?.contains("1.3.0.0") == true)
        #expect(mini.unavailabilityReason(for: .setFaderMuteFunction(.a, .toStream2)) != nil)
        #expect(mini.unavailabilityReason(for: .setRouter(.game, .broadcastMix, true)) == nil)

        #expect(miniRecent.supportsStreamMix2)
        #expect(miniRecent.firmwareNeededForStreamMix2 == nil)
        #expect(miniRecent.outputs.contains(.streamMix2))
        #expect(miniRecent.unavailabilityReason(for: .setRouter(.game, .streamMix2, true)) == nil)

        #expect(!full.supportsStreamMix2)
        #expect(full.firmwareNeededForStreamMix2 == VersionNumber(1, 5, 0, 0))
    }

    @Test func verrouillageDesFadersReserveALaGrande() {
        #expect(!mini.supportsFaderLock)
        #expect(!miniRecent.supportsFaderLock)
        #expect(full.supportsFaderLock)
    }

    @Test func resteDesCapacites() {
        #expect(mini.supportsSubmixes)
        #expect(!DeviceCapabilities(deviceType: .mini, firmware: VersionNumber(1, 2, 0, 45)).supportsSubmixes)
        #expect(mini.supportsAnimations)
        #expect(mini.supportsVodMode)
        #expect(!full.supportsVodMode)
        #expect(mini.usesMiniEqualiser)
        #expect(!mini.hasVoiceEffects && !mini.hasSampler && !mini.hasScribbles)
        #expect(mini.buttons == Button.miniButtons)
        #expect(mini.simpleColourTargets == [.global, .accent])
        #expect(!mini.animationModes.contains(.ripple))
        #expect(mini.unavailabilityReason(for: .setAnimationMode(.ripple)) != nil)
        #expect(mini.unavailabilityReason(for: .setButtonColours(.effectFx, "000000", nil)) != nil)
        #expect(mini.unavailabilityReason(for: .setButtonColours(.bleep, "000000", nil)) == nil)
        #expect(mini.unavailabilityReason(for: .setRouter(.chat, .chatMic, true)) != nil)
        #expect(mini.unavailabilityReason(for: .setWakeCommands([.setRouter(.game, .streamMix2, true)])) != nil)
    }

    @Test func capacitesDeLAppareilReel() throws {
        let mixer = try #require(try fixture().decode(DaemonStatus.self).mixers["MASQUE"])
        #expect(mixer.capabilities == mini)
        // Sur tous les exemples, seuls ceux qui visent Stream Mix 2 seraient refusés : il n'y en a pas.
        #expect(GoXLRCommand.examples.allSatisfy { mixer.capabilities.unavailabilityReason(for: $0) == nil })
    }
}
