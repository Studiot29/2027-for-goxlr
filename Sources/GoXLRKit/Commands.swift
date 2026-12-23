import Foundation

/// Commandes qu'une GoXLR Mini accepte, encodées exactement comme l'énumération `GoXLRCommand`
/// du moteur (vendor/goxlr-utility/ipc/src/lib.rs), au format « externally tagged » de serde :
///
/// - un champ   : `{"SetGateActive": true}`
/// - plusieurs  : `{"SetVolume": ["Mic", 200]}`
/// - aucun `()` : `{"SaveProfile": []}`
///
/// Volontairement absent : tout ce qui touche au firmware (`RunFirmwareUpdate`,
/// `ContinueFirmwareUpdate`, `ClearFirmwareState`, l'envoi d'un fichier de firmware), les
/// commandes réservées à la grande GoXLR (effets, sampler, petits écrans, molettes, égaliseur
/// 10 bandes, verrouillage des faders) et les commandes du daemon lui-même (`StopDaemon`, etc.).
public enum GoXLRCommand: Sendable, Equatable, Encodable {
    // Faders et mixage
    case setFader(FaderName, ChannelName)
    case setFaderMuteFunction(FaderName, MuteFunction)
    case setFaderMuteState(FaderName, MuteState)
    /// Volume de 0 à 255.
    case setVolume(ChannelName, UInt8)
    case setRouter(InputDevice, OutputDevice, Bool)

    // Bouton Cough et bip
    case setCoughMuteFunction(MuteFunction)
    case setCoughIsHold(Bool)
    /// Refusé par le moteur quand le bouton est en mode maintien.
    case setCoughMuteState(MuteState)
    /// Volume du bip en dB (−36 à 0).
    case setSwearButtonVolume(Int8)

    // Micro
    case setMicrophoneType(MicrophoneType)
    /// Gain en dB (0 à 72). Change aussi le type de micro actif.
    case setMicrophoneGain(MicrophoneType, UInt16)
    /// Gain en dB (−9 à 9).
    case setEqMiniGain(MiniEqFrequencies, Int8)
    /// Fréquence en Hz, dans `MiniEqFrequencies.frequencyRange`.
    case setEqMiniFreq(MiniEqFrequencies, Double)
    case setGateThreshold(Int8)
    case setGateAttenuation(UInt8)
    case setGateAttack(GateTimes)
    case setGateRelease(GateTimes)
    case setGateActive(Bool)
    case setCompressorThreshold(Int8)
    case setCompressorRatio(CompressorRatio)
    case setCompressorAttack(CompressorAttackTime)
    case setCompressorReleaseTime(CompressorReleaseTime)
    case setCompressorMakeupGain(Int8)
    /// Dé-esseur en % (l'orthographe « Deeser » est celle du moteur).
    case setDeeser(UInt8)
    case setElementDisplayMode(DisplayModeComponents, DisplayMode)

    // Éclairage (couleurs « RRGGBB »)
    case setAnimationMode(AnimationMode)
    case setAnimationMod1(UInt8)
    case setAnimationMod2(UInt8)
    case setAnimationWaterfall(WaterfallDirection)
    case setGlobalColour(String)
    case setFaderDisplayStyle(FaderName, FaderDisplayStyle)
    case setFaderColours(FaderName, String, String)
    case setAllFaderColours(String, String)
    case setAllFaderDisplayStyle(FaderDisplayStyle)
    case setButtonColours(Button, String, String?)
    case setButtonOffStyle(Button, ButtonColourOffStyle)
    case setButtonGroupColours(ButtonColourGroups, String, String?)
    case setButtonGroupOffStyle(ButtonColourGroups, ButtonColourOffStyle)
    case setSimpleColour(SimpleColourTargets, String)

    // Profils
    case newProfile(String)
    /// Le booléen demande de mémoriser ce profil comme profil de démarrage.
    case loadProfile(String, Bool)
    case loadProfileColours(String)
    case saveProfile
    case saveProfileAs(String)
    case deleteProfile(String)
    case reloadSettings
    case newMicProfile(String)
    case loadMicProfile(String, Bool)
    case saveMicProfile
    case saveMicProfileAs(String)
    case deleteMicProfile(String)

    // Automatisations
    case setShutdownCommands([GoXLRCommand])
    case setSleepCommands([GoXLRCommand])
    case setWakeCommands([GoXLRCommand])

    // Réglages
    /// Durée de l'appui long en ms.
    case setMuteHoldDuration(UInt16)
    case setVCMuteAlsoMuteCM(Bool)
    case setVodMode(VodMode)
    case setMonitorMix(OutputDevice)

    // Submix
    case setSubMixEnabled(Bool)
    case setSubMixVolume(ChannelName, UInt8)
    case setSubMixLinked(ChannelName, Bool)
    case setSubMixOutputMix(OutputDevice, Mix)

    /// Nom de la variante côté moteur.
    public var name: String {
        guard case let .object(o) = jsonValue, let key = o.keys.first else { return "" }
        return key
    }

    /// Forme JSON attendue par le moteur.
    public var jsonValue: JSONValue {
        func s<E: EngineEnum>(_ e: E) -> JSONValue { .string(e.rawValue) }
        func n<I: BinaryInteger>(_ i: I) -> JSONValue { .int(Int64(i)) }
        func t(_ name: String, _ fields: JSONValue...) -> JSONValue {
            .object([name: fields.count == 1 ? fields[0] : .array(fields)])
        }
        func opt(_ text: String?) -> JSONValue { text.map(JSONValue.string) ?? .null }
        func list(_ commands: [GoXLRCommand]) -> JSONValue { .array(commands.map(\.jsonValue)) }

        switch self {
        case let .setFader(f, c): return t("SetFader", s(f), s(c))
        case let .setFaderMuteFunction(f, m): return t("SetFaderMuteFunction", s(f), s(m))
        case let .setFaderMuteState(f, m): return t("SetFaderMuteState", s(f), s(m))
        case let .setVolume(c, v): return t("SetVolume", s(c), n(v))
        case let .setRouter(i, o, on): return t("SetRouter", s(i), s(o), .bool(on))

        case let .setCoughMuteFunction(m): return t("SetCoughMuteFunction", s(m))
        case let .setCoughIsHold(b): return t("SetCoughIsHold", .bool(b))
        case let .setCoughMuteState(m): return t("SetCoughMuteState", s(m))
        case let .setSwearButtonVolume(v): return t("SetSwearButtonVolume", n(v))

        case let .setMicrophoneType(m): return t("SetMicrophoneType", s(m))
        case let .setMicrophoneGain(m, g): return t("SetMicrophoneGain", s(m), n(g))
        case let .setEqMiniGain(f, g): return t("SetEqMiniGain", s(f), n(g))
        case let .setEqMiniFreq(f, hz): return t("SetEqMiniFreq", s(f), .double(hz))
        case let .setGateThreshold(v): return t("SetGateThreshold", n(v))
        case let .setGateAttenuation(v): return t("SetGateAttenuation", n(v))
        case let .setGateAttack(v): return t("SetGateAttack", n(v.index))
        case let .setGateRelease(v): return t("SetGateRelease", n(v.index))
        case let .setGateActive(b): return t("SetGateActive", .bool(b))
        case let .setCompressorThreshold(v): return t("SetCompressorThreshold", n(v))
        case let .setCompressorRatio(v): return t("SetCompressorRatio", n(v.index))
        case let .setCompressorAttack(v): return t("SetCompressorAttack", n(v.index))
        case let .setCompressorReleaseTime(v): return t("SetCompressorReleaseTime", n(v.index))
        case let .setCompressorMakeupGain(v): return t("SetCompressorMakeupGain", n(v))
        case let .setDeeser(v): return t("SetDeeser", n(v))
        case let .setElementDisplayMode(c, m): return t("SetElementDisplayMode", s(c), s(m))

        case let .setAnimationMode(m): return t("SetAnimationMode", s(m))
        case let .setAnimationMod1(v): return t("SetAnimationMod1", n(v))
        case let .setAnimationMod2(v): return t("SetAnimationMod2", n(v))
        case let .setAnimationWaterfall(d): return t("SetAnimationWaterfall", s(d))
        case let .setGlobalColour(c): return t("SetGlobalColour", .string(c))
        case let .setFaderDisplayStyle(f, d): return t("SetFaderDisplayStyle", s(f), s(d))
        case let .setFaderColours(f, a, b): return t("SetFaderColours", s(f), .string(a), .string(b))
        case let .setAllFaderColours(a, b): return t("SetAllFaderColours", .string(a), .string(b))
        case let .setAllFaderDisplayStyle(d): return t("SetAllFaderDisplayStyle", s(d))
        case let .setButtonColours(b, one, two): return t("SetButtonColours", s(b), .string(one), opt(two))
        case let .setButtonOffStyle(b, o): return t("SetButtonOffStyle", s(b), s(o))
        case let .setButtonGroupColours(g, one, two): return t("SetButtonGroupColours", s(g), .string(one), opt(two))
        case let .setButtonGroupOffStyle(g, o): return t("SetButtonGroupOffStyle", s(g), s(o))
        case let .setSimpleColour(target, c): return t("SetSimpleColour", s(target), .string(c))

        case let .newProfile(name): return t("NewProfile", .string(name))
        case let .loadProfile(name, persist): return t("LoadProfile", .string(name), .bool(persist))
        case let .loadProfileColours(name): return t("LoadProfileColours", .string(name))
        case .saveProfile: return t("SaveProfile")
        case let .saveProfileAs(name): return t("SaveProfileAs", .string(name))
        case let .deleteProfile(name): return t("DeleteProfile", .string(name))
        case .reloadSettings: return t("ReloadSettings")
        case let .newMicProfile(name): return t("NewMicProfile", .string(name))
        case let .loadMicProfile(name, persist): return t("LoadMicProfile", .string(name), .bool(persist))
        case .saveMicProfile: return t("SaveMicProfile")
        case let .saveMicProfileAs(name): return t("SaveMicProfileAs", .string(name))
        case let .deleteMicProfile(name): return t("DeleteMicProfile", .string(name))

        case let .setShutdownCommands(c): return t("SetShutdownCommands", list(c))
        case let .setSleepCommands(c): return t("SetSleepCommands", list(c))
        case let .setWakeCommands(c): return t("SetWakeCommands", list(c))

        case let .setMuteHoldDuration(ms): return t("SetMuteHoldDuration", n(ms))
        case let .setVCMuteAlsoMuteCM(b): return t("SetVCMuteAlsoMuteCM", .bool(b))
        case let .setVodMode(m): return t("SetVodMode", s(m))
        case let .setMonitorMix(o): return t("SetMonitorMix", s(o))

        case let .setSubMixEnabled(b): return t("SetSubMixEnabled", .bool(b))
        case let .setSubMixVolume(c, v): return t("SetSubMixVolume", s(c), n(v))
        case let .setSubMixLinked(c, b): return t("SetSubMixLinked", s(c), .bool(b))
        case let .setSubMixOutputMix(o, m): return t("SetSubMixOutputMix", s(o), s(m))
        }
    }

    public func encode(to encoder: Encoder) throws {
        try jsonValue.encode(to: encoder)
    }
}

/// Requête au moteur (`DaemonRequest`), limitée à ce dont l'app a besoin.
/// Les variantes de mise à jour du firmware n'existent pas ici, exprès.
public enum DaemonRequest: Sendable, Equatable, Encodable {
    case ping
    case getStatus
    /// Niveau instantané du micro de l'appareil.
    case getMicLevel(serial: String)
    case command(serial: String, GoXLRCommand)

    public var jsonValue: JSONValue {
        switch self {
        case .ping: .string("Ping")
        case .getStatus: .string("GetStatus")
        case let .getMicLevel(serial): .object(["GetMicLevel": .string(serial)])
        case let .command(serial, command): .object(["Command": .array([.string(serial), command.jsonValue])])
        }
    }

    public func encode(to encoder: Encoder) throws {
        try jsonValue.encode(to: encoder)
    }
}

/// Réponse du moteur (`DaemonResponse`).
public enum DaemonResponse: Sendable, Equatable {
    case ok
    case error(String)
    case micLevel(Double)
    /// État complet, en JSON brut (à décoder en `DaemonStatus`).
    case status(JSONValue)
    case patch([JSONPatchOperation])

    public init(json: JSONValue) throws {
        if json.stringValue == "Ok" {
            self = .ok
        } else if let message = json["Error"]?.stringValue {
            self = .error(message)
        } else if let level = json["MicLevel"]?.doubleValue {
            self = .micLevel(level)
        } else if let status = json["Status"] {
            self = .status(status)
        } else if let patch = json["Patch"] {
            self = .patch(try JSONPatchOperation.list(from: patch))
        } else {
            throw GoXLRError.unexpectedResponse(String(json.serialized().prefix(120)))
        }
    }
}

public enum GoXLRError: Error, Equatable, LocalizedError {
    /// Le moteur a répondu `Error(...)`.
    case engine(String)
    case unexpectedResponse(String)
    case notConnected
    case noDevice
    case timeout
    /// Commande refusée avant l'envoi : l'appareil ou son firmware ne sait pas la faire.
    case unavailable(String)
    case http(Int)

    public var errorDescription: String? {
        switch self {
        case let .engine(message): L("Le moteur a refusé : \(message)", "The engine refused: \(message)")
        case let .unexpectedResponse(text): L("Réponse inattendue du moteur : \(text)", "Unexpected response from the engine: \(text)")
        case .notConnected: L("Le moteur ne répond pas.", "The engine isn't responding.")
        case .noDevice: L("Aucune GoXLR branchée.", "No GoXLR connected.")
        case .timeout: L("Le moteur n'a pas répondu à temps.", "The engine didn't respond in time.")
        case let .unavailable(reason): reason
        case let .http(code): L("Erreur HTTP \(code).", "HTTP error \(code).")
        }
    }
}

extension GoXLRCommand {
    /// Un exemple de chaque commande, pour les tests et pour l'essai de format sur le moteur.
    public static let examples: [GoXLRCommand] = [
        .setFader(.a, .mic), .setFaderMuteFunction(.b, .toVoiceChat), .setFaderMuteState(.c, .mutedToX),
        .setVolume(.music, 128), .setRouter(.microphone, .broadcastMix, true),
        .setCoughMuteFunction(.all), .setCoughIsHold(true), .setCoughMuteState(.unmuted),
        .setSwearButtonVolume(-20),
        .setMicrophoneType(.dynamic), .setMicrophoneGain(.dynamic, 40),
        .setEqMiniGain(.equalizer90Hz, -3), .setEqMiniFreq(.equalizer250Hz, 120.5),
        .setGateThreshold(-50), .setGateAttenuation(50),
        .setGateAttack(GateTimes(nearest: 10)), .setGateRelease(GateTimes(nearest: 200)), .setGateActive(true),
        .setCompressorThreshold(-15), .setCompressorRatio(CompressorRatio(nearest: 3.2)),
        .setCompressorAttack(CompressorAttackTime(nearest: 2)),
        .setCompressorReleaseTime(CompressorReleaseTime(nearest: 100)), .setCompressorMakeupGain(5),
        .setDeeser(10), .setElementDisplayMode(.noiseGate, .advanced),
        .setAnimationMode(.noAnimation), .setAnimationMod1(1), .setAnimationMod2(2), .setAnimationWaterfall(.off),
        .setGlobalColour("4000FF"), .setFaderDisplayStyle(.a, .gradient),
        .setFaderColours(.a, "000000", "4000FF"), .setAllFaderColours("000000", "4000FF"),
        .setAllFaderDisplayStyle(.twoColour),
        .setButtonColours(.bleep, "00FF08", "4000FF"), .setButtonColours(.cough, "00FF08", nil),
        .setButtonOffStyle(.cough, .dimmed),
        .setButtonGroupColours(.faderMute, "00FF08", nil), .setButtonGroupOffStyle(.faderMute, .colour2),
        .setSimpleColour(.accent, "4000FF"),
        .newProfile("Essai"), .loadProfile("Essai", false), .loadProfileColours("Essai"), .saveProfile,
        .saveProfileAs("Essai 2"), .deleteProfile("Essai"), .reloadSettings,
        .newMicProfile("Essai"), .loadMicProfile("Essai", true), .saveMicProfile,
        .saveMicProfileAs("Essai 2"), .deleteMicProfile("Essai"),
        .setShutdownCommands([.setFaderMuteState(.a, .mutedToAll), .saveProfile]),
        .setSleepCommands([]), .setWakeCommands([.setVolume(.mic, 255)]),
        .setMuteHoldDuration(500), .setVCMuteAlsoMuteCM(true), .setVodMode(.routable),
        .setMonitorMix(.headphones),
        .setSubMixEnabled(false), .setSubMixVolume(.mic, 200), .setSubMixLinked(.mic, true),
        .setSubMixOutputMix(.headphones, .b),
    ]
}
