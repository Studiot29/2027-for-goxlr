import Foundation

// Modèle de l'état renvoyé par `GET /api/get-devices` et par la requête `GetStatus`
// (vendor/goxlr-utility/ipc/src/device.rs). Les champs inconnus sont ignorés.
// Les parties propres à la grande GoXLR (effets, sampler) sont gardées en JSON brut.

public struct DaemonStatus: Codable, Sendable, Equatable {
    public var config: DaemonConfig
    /// État des mises à jour de firmware par numéro de série. Lecture seule : cette
    /// bibliothèque n'envoie aucune commande de firmware.
    public var firmware: [String: JSONValue]
    /// Appareils branchés, par numéro de série.
    public var mixers: [String: MixerStatus]
    public var paths: Paths
    public var files: Files
}

extension DaemonStatus {
    /// Décode l'état et rend aussi les variantes d'énumération inconnues rencontrées (remplacées
    /// par leur `fallback`), triées par chemin.
    public static func decode(reportingUnknownsFrom json: JSONValue) throws -> (status: DaemonStatus, unknown: [UnknownEngineValue]) {
        let log = UnknownEngineValueLog()
        let decoder = JSONDecoder()
        decoder.userInfo[UnknownEngineValueLog.key] = log
        let status = try decoder.decode(DaemonStatus.self, from: json.serializedData())
        return (status, log.values.sorted { $0.path.lexicographicallyPrecedes($1.path) })
    }
}

public struct DaemonConfig: Codable, Sendable, Equatable {
    public var httpSettings: HttpSettings
    public var daemonVersion: String
    public var driverInterface: DriverDetails
    public var latestFirmware: EnumMap<DeviceType, FirmwareDetails?>?
    public var locale: Locale
    public var activation: Activation
    public var autostartEnabled: Bool
    public var showTrayIcon: Bool
    public var ttsEnabled: Bool?
    public var allowNetworkAccess: Bool
    public var logLevel: LogLevel
    public var firmwareSource: FirmwareSource
    public var openUiOnLaunch: Bool
    public var platform: String
    /// Absent des moteurs sans le correctif macOS.
    public var handleMacosAggregates: Bool?

    enum CodingKeys: String, CodingKey {
        case httpSettings = "http_settings", daemonVersion = "daemon_version"
        case driverInterface = "driver_interface", latestFirmware = "latest_firmware"
        case locale, activation, autostartEnabled = "autostart_enabled"
        case showTrayIcon = "show_tray_icon", ttsEnabled = "tts_enabled"
        case allowNetworkAccess = "allow_network_access", logLevel = "log_level"
        case firmwareSource = "firmware_source", openUiOnLaunch = "open_ui_on_launch"
        case platform, handleMacosAggregates = "handle_macos_aggregates"
    }

    public struct HttpSettings: Codable, Sendable, Equatable {
        public var enabled: Bool
        public var bindAddress: String
        public var corsEnabled: Bool
        public var port: UInt16

        enum CodingKeys: String, CodingKey {
            case enabled, bindAddress = "bind_address", corsEnabled = "cors_enabled", port
        }
    }

    public struct DriverDetails: Codable, Sendable, Equatable {
        public var interface: DriverInterface
        public var version: VersionNumber?
    }

    public struct Locale: Codable, Sendable, Equatable {
        public var userLocale: String?
        public var systemLocale: String

        enum CodingKeys: String, CodingKey {
            case userLocale = "user_locale", systemLocale = "system_locale"
        }
    }

    public struct Activation: Codable, Sendable, Equatable {
        public var activePath: String?
        public var appPath: String?

        enum CodingKeys: String, CodingKey {
            case activePath = "active_path", appPath = "app_path"
        }
    }
}

public struct FirmwareDetails: Codable, Sendable, Equatable {
    public var version: VersionNumber
    public var changeLog: String?

    enum CodingKeys: String, CodingKey {
        case version, changeLog = "change_log"
    }
}

/// Numéro de version du moteur : tableau JSON `[majeur, mineur, correctif|null, build|null]`.
public struct VersionNumber: Codable, Sendable, Hashable, Comparable, CustomStringConvertible {
    public var major: UInt32
    public var minor: UInt32
    public var patch: UInt32?
    public var build: UInt32?

    public init(_ major: UInt32, _ minor: UInt32, _ patch: UInt32? = nil, _ build: UInt32? = nil) {
        self.major = major
        self.minor = minor
        self.patch = patch
        self.build = build
    }

    public init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        major = try container.decode(UInt32.self)
        minor = try container.decode(UInt32.self)
        patch = container.isAtEnd ? nil : try container.decode(UInt32?.self)
        build = container.isAtEnd ? nil : try container.decode(UInt32?.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        try container.encode(major)
        try container.encode(minor)
        try container.encode(patch)
        try container.encode(build)
    }

    /// Même ordre que le moteur : une version avec correctif ou build est plus grande
    /// que la même version sans.
    public static func < (a: VersionNumber, b: VersionNumber) -> Bool {
        if a.major != b.major { return a.major < b.major }
        if a.minor != b.minor { return a.minor < b.minor }
        switch (a.patch, b.patch) {
        case let (x?, y?) where x != y: return x < y
        case (nil, _?): return true
        case (_?, nil): return false
        default: break
        }
        switch (a.build, b.build) {
        case let (x?, y?) where x != y: return x < y
        case (nil, _?): return true
        default: return false
        }
    }

    public var description: String {
        var text = "\(major).\(minor)"
        if let patch {
            text += ".\(patch)"
            if let build { text += ".\(build)" }
        }
        return text
    }
}

public struct MixerStatus: Codable, Sendable, Equatable {
    public var hardware: HardwareStatus
    /// Listes de commandes jouées à l'arrêt, à la veille et au réveil (format `GoXLRCommand`).
    public var shutdownCommands: [JSONValue]
    public var sleepCommands: [JSONValue]
    public var wakeCommands: [JSONValue]
    public var faderStatus: EnumMap<FaderName, FaderStatus>
    public var micStatus: MicSettings
    public var levels: Levels
    /// Matrice de routage : entrée → sortie → actif.
    public var router: EnumMap<InputDevice, EnumMap<OutputDevice, Bool>>
    public var coughButton: CoughButton
    public var lighting: Lighting
    /// Effets de voix (grande GoXLR) : `nil` sur une Mini.
    public var effects: JSONValue?
    /// Sampler (grande GoXLR) : `nil` sur une Mini.
    public var sampler: JSONValue?
    public var settings: Settings
    /// Boutons physiquement enfoncés en ce moment.
    public var buttonDown: EnumMap<Button, Bool>
    public var profileName: String
    public var micProfileName: String

    enum CodingKeys: String, CodingKey {
        case hardware, shutdownCommands = "shutdown_commands", sleepCommands = "sleep_commands"
        case wakeCommands = "wake_commands", faderStatus = "fader_status", micStatus = "mic_status"
        case levels, router, coughButton = "cough_button", lighting, effects, sampler, settings
        case buttonDown = "button_down", profileName = "profile_name", micProfileName = "mic_profile_name"
    }

    /// Volume (0 à 255) d'un canal.
    public func volume(of channel: ChannelName) -> UInt8 {
        levels.volumes[channel] ?? 0
    }

    /// Vrai si la case de routage est active.
    public func isRouted(_ input: InputDevice, to output: OutputDevice) -> Bool {
        router[input]?[output] ?? false
    }
}

public struct HardwareStatus: Codable, Sendable, Equatable {
    public var versions: FirmwareVersions
    /// Identifiant de l'appareil dans toutes les commandes. À ne jamais afficher.
    public var serialNumber: String
    public var manufacturedDate: String
    public var deviceType: DeviceType
    public var colourWay: ColourWay
    public var usbDevice: UsbProductInformation

    enum CodingKeys: String, CodingKey {
        case versions, serialNumber = "serial_number", manufacturedDate = "manufactured_date"
        case deviceType = "device_type", colourWay = "colour_way", usbDevice = "usb_device"
    }
}

public struct FirmwareVersions: Codable, Sendable, Equatable {
    public var firmware: VersionNumber
    public var fpgaCount: UInt32
    public var dice: VersionNumber

    enum CodingKeys: String, CodingKey {
        case firmware, fpgaCount = "fpga_count", dice
    }
}

public struct UsbProductInformation: Codable, Sendable, Equatable {
    public var manufacturerName: String
    public var productName: String
    public var version: [UInt8]
    public var busNumber: UInt8
    public var address: UInt8
    public var identifier: String?

    enum CodingKeys: String, CodingKey {
        case manufacturerName = "manufacturer_name", productName = "product_name", version
        case busNumber = "bus_number", address, identifier
    }
}

public struct FaderStatus: Codable, Sendable, Equatable {
    public var channel: ChannelName
    public var muteType: MuteFunction
    /// Petit écran du fader (grande GoXLR) : `nil` sur une Mini.
    public var scribble: JSONValue?
    public var muteState: MuteState

    enum CodingKeys: String, CodingKey {
        case channel, muteType = "mute_type", scribble, muteState = "mute_state"
    }
}

public struct CoughButton: Codable, Sendable, Equatable {
    /// `true` = bascule ; `false` = maintien (le moteur refuse alors `SetCoughMuteState`).
    public var isToggle: Bool
    public var muteType: MuteFunction
    public var state: MuteState

    enum CodingKeys: String, CodingKey {
        case isToggle = "is_toggle", muteType = "mute_type", state
    }
}

public struct MicSettings: Codable, Sendable, Equatable {
    public var micType: MicrophoneType
    /// Gain en dB (0 à 72) mémorisé pour chaque type de micro.
    public var micGains: EnumMap<MicrophoneType, UInt16>
    /// Égaliseur 10 bandes de la grande GoXLR (présent mais sans effet sur une Mini).
    public var equaliser: Equaliser
    /// Égaliseur 6 bandes de la Mini.
    public var equaliserMini: EqualiserMini
    public var noiseGate: NoiseGate
    public var compressor: Compressor

    enum CodingKeys: String, CodingKey {
        case micType = "mic_type", micGains = "mic_gains", equaliser
        case equaliserMini = "equaliser_mini", noiseGate = "noise_gate", compressor
    }

    /// Gain du type de micro actif.
    public var activeGain: UInt16 { micGains[micType] ?? 0 }
}

public struct Equaliser: Codable, Sendable, Equatable {
    public var gain: EnumMap<EqFrequencies, Int8>
    public var frequency: EnumMap<EqFrequencies, Double>
}

public struct EqualiserMini: Codable, Sendable, Equatable {
    /// Gain en dB (−9 à 9) par bande.
    public var gain: EnumMap<MiniEqFrequencies, Int8>
    /// Fréquence en Hz par bande.
    public var frequency: EnumMap<MiniEqFrequencies, Double>
}

public struct NoiseGate: Codable, Sendable, Equatable {
    public var threshold: Int8
    public var attack: GateTimes
    public var release: GateTimes
    public var enabled: Bool
    public var attenuation: UInt8
}

public struct Compressor: Codable, Sendable, Equatable {
    public var threshold: Int8
    public var ratio: CompressorRatio
    public var attack: CompressorAttackTime
    public var release: CompressorReleaseTime
    public var makeupGain: Int8

    enum CodingKeys: String, CodingKey {
        case threshold, ratio, attack, release, makeupGain = "makeup_gain"
    }
}

public struct Levels: Codable, Sendable, Equatable {
    /// Vrai si le firmware sait faire les submix (cette valeur vient du moteur).
    public var submixSupported: Bool
    /// Sortie écoutée au casque.
    public var outputMonitor: OutputDevice
    /// Volume (0 à 255) par canal.
    public var volumes: EnumMap<ChannelName, UInt8>
    /// `nil` tant que les submix ne sont pas activés.
    public var submix: Submixes?
    /// Volume du bip en dB.
    public var bleep: Int8
    /// Dé-esseur en %.
    public var deess: UInt8

    enum CodingKeys: String, CodingKey {
        case submixSupported = "submix_supported", outputMonitor = "output_monitor"
        case volumes, submix, bleep, deess
    }
}

public struct Submixes: Codable, Sendable, Equatable {
    public var inputs: EnumMap<SubMixChannelName, Submix>
    public var outputs: EnumMap<OutputDevice, Mix>
}

public struct Submix: Codable, Sendable, Equatable {
    public var volume: UInt8
    public var linked: Bool
    public var ratio: Double
}

public struct Lighting: Codable, Sendable, Equatable {
    public var animation: AnimationLighting
    public var faders: EnumMap<FaderName, FaderLighting>
    public var buttons: EnumMap<Button, ButtonLighting>
    public var simple: EnumMap<SimpleColourTargets, OneColour>
    /// Boutons de banque du sampler (grande GoXLR) : vide sur une Mini.
    public var sampler: JSONValue
    /// Molettes d'effets (grande GoXLR) : vide sur une Mini.
    public var encoders: JSONValue
}

public struct AnimationLighting: Codable, Sendable, Equatable {
    public var supported: Bool
    public var mode: AnimationMode
    public var mod1: UInt8
    public var mod2: UInt8
    public var waterfallDirection: WaterfallDirection

    enum CodingKeys: String, CodingKey {
        case supported, mode, mod1, mod2, waterfallDirection = "waterfall_direction"
    }
}

public struct ButtonLighting: Codable, Sendable, Equatable {
    public var offStyle: ButtonColourOffStyle
    public var colours: TwoColours

    enum CodingKeys: String, CodingKey {
        case offStyle = "off_style", colours
    }
}

public struct FaderLighting: Codable, Sendable, Equatable {
    public var style: FaderDisplayStyle
    public var colours: TwoColours
}

/// Couleurs « RRGGBB » sans dièse.
public struct OneColour: Codable, Sendable, Equatable {
    public var colourOne: String

    enum CodingKeys: String, CodingKey {
        case colourOne = "colour_one"
    }
}

public struct TwoColours: Codable, Sendable, Equatable {
    public var colourOne: String
    public var colourTwo: String

    enum CodingKeys: String, CodingKey {
        case colourOne = "colour_one", colourTwo = "colour_two"
    }
}

public struct Settings: Codable, Sendable, Equatable {
    public var display: Display
    /// Durée de l'appui long sur un bouton de mute, en ms.
    public var muteHoldDuration: UInt16
    public var vcMuteAlsoMuteCm: Bool
    public var enableMonitorWithFx: Bool
    public var resetSamplerOnClear: Bool
    public var lockFaders: Bool
    public var fadeDuration: UInt32
    public var vodMode: VodMode

    enum CodingKeys: String, CodingKey {
        case display, muteHoldDuration = "mute_hold_duration", vcMuteAlsoMuteCm = "vc_mute_also_mute_cm"
        case enableMonitorWithFx = "enable_monitor_with_fx", resetSamplerOnClear = "reset_sampler_on_clear"
        case lockFaders = "lock_faders", fadeDuration = "fade_duration", vodMode = "vod_mode"
    }

    public struct Display: Codable, Sendable, Equatable {
        public var gate: DisplayMode
        public var compressor: DisplayMode
        public var equaliser: DisplayMode
        public var equaliserFine: DisplayMode

        enum CodingKeys: String, CodingKey {
            case gate, compressor, equaliser, equaliserFine = "equaliser_fine"
        }
    }
}

public struct Paths: Codable, Sendable, Equatable {
    public var profileDirectory: String
    public var micProfileDirectory: String
    public var samplesDirectory: String
    public var presetsDirectory: String
    public var iconsDirectory: String
    public var logsDirectory: String

    enum CodingKeys: String, CodingKey {
        case profileDirectory = "profile_directory", micProfileDirectory = "mic_profile_directory"
        case samplesDirectory = "samples_directory", presetsDirectory = "presets_directory"
        case iconsDirectory = "icons_directory", logsDirectory = "logs_directory"
    }
}

public struct Files: Codable, Sendable, Equatable {
    /// Noms des profils enregistrés (sans extension).
    public var profiles: [String]
    /// Noms des profils micro enregistrés.
    public var micProfiles: [String]
    public var presets: [String]
    public var samples: [String: SampleFile]
    public var icons: [String]

    enum CodingKeys: String, CodingKey {
        case profiles, micProfiles = "mic_profiles", presets, samples, icons
    }

    public struct SampleFile: Codable, Sendable, Equatable {
        public var name: String
        public var gainPct: UInt8

        enum CodingKeys: String, CodingKey {
            case name, gainPct = "gain_pct"
        }
    }
}
