import Foundation

/// Ce que l'appareil branché sait faire, selon son modèle et son firmware.
/// Seuils repris de `device_supports_*` (vendor/goxlr-utility/daemon/src/device.rs).
public struct DeviceCapabilities: Sendable, Equatable {
    public let deviceType: DeviceType
    public let firmware: VersionNumber

    public init(deviceType: DeviceType, firmware: VersionNumber) {
        self.deviceType = deviceType
        self.firmware = firmware
    }

    public init(hardware: HardwareStatus) {
        self.init(deviceType: hardware.deviceType, firmware: hardware.versions.firmware)
    }

    /// Firmware minimal pour « Stream Mix 2 » sur une Mini.
    public static let streamMix2MiniFirmware = VersionNumber(1, 3, 0, 0)
    /// Firmware minimal pour « Stream Mix 2 » sur une grande GoXLR.
    public static let streamMix2FullFirmware = VersionNumber(1, 5, 0, 0)

    public var isMini: Bool { deviceType == .mini }

    /// Sortie « Stream Mix 2 » : firmware 1.3.0.0 sur une Mini, 1.5.0.0 sur la grande.
    public var supportsStreamMix2: Bool {
        switch deviceType {
        case .unknown: true
        case .full: firmware >= Self.streamMix2FullFirmware
        case .mini: firmware >= Self.streamMix2MiniFirmware
        }
    }

    /// Firmware qu'il faudrait pour « Stream Mix 2 », ou `nil` si c'est déjà disponible.
    public var firmwareNeededForStreamMix2: VersionNumber? {
        guard !supportsStreamMix2 else { return nil }
        return deviceType == .full ? Self.streamMix2FullFirmware : Self.streamMix2MiniFirmware
    }

    /// Submix : firmware 1.2.0.46 sur une Mini, 1.4.2.107 sur la grande.
    public var supportsSubmixes: Bool {
        switch deviceType {
        case .unknown: false
        case .full: firmware >= VersionNumber(1, 4, 2, 107)
        case .mini: firmware >= VersionNumber(1, 2, 0, 46)
        }
    }

    /// Animations lumineuses : firmware 1.1.8.0 sur une Mini, 1.3.40.0 sur la grande.
    public var supportsAnimations: Bool {
        switch deviceType {
        case .unknown: true
        case .full: firmware >= VersionNumber(1, 3, 40, 0)
        case .mini: firmware >= VersionNumber(1, 1, 8, 0)
        }
    }

    /// Mode VOD : toute Mini, ou une grande GoXLR avec « Stream Mix 2 ».
    public var supportsVodMode: Bool {
        deviceType == .mini || (deviceType == .full && supportsStreamMix2)
    }

    /// Verrouillage des faders : faders motorisés, donc grande GoXLR seulement.
    public var supportsFaderLock: Bool { deviceType == .full }

    /// Effets de voix, sampler et petits écrans : grande GoXLR seulement.
    public var hasVoiceEffects: Bool { deviceType == .full }
    public var hasSampler: Bool { deviceType == .full }
    public var hasScribbles: Bool { deviceType == .full }

    /// La Mini a un égaliseur 6 bandes, la grande un 10 bandes.
    public var usesMiniEqualiser: Bool { deviceType == .mini }

    /// Boutons éclairés présents sur l'appareil.
    public var buttons: [Button] { isMini ? Button.miniButtons : Button.allCases }

    /// Cibles de couleur simple présentes sur l'appareil.
    public var simpleColourTargets: [SimpleColourTargets] {
        isMini ? SimpleColourTargets.miniTargets : SimpleColourTargets.allCases
    }

    /// Sorties de routage utilisables (sans « Stream Mix 2 » si le firmware ne l'a pas).
    public var outputs: [OutputDevice] {
        OutputDevice.allCases.filter { $0 != .streamMix2 || supportsStreamMix2 }
    }

    /// Cibles de mute utilisables (sans celles qui visent « Stream Mix 2 » si absent).
    public var muteFunctions: [MuteFunction] {
        MuteFunction.allCases.filter { supportsStreamMix2 || ($0 != .toStream2 && $0 != .toStreams) }
    }

    /// Modes d'animation utilisables (« Ripple » est refusé sur une Mini).
    public var animationModes: [AnimationMode] {
        guard supportsAnimations else { return [] }
        return AnimationMode.allCases.filter { !isMini || $0 != .ripple }
    }

    private var streamMix2Reason: String {
        let needed = firmwareNeededForStreamMix2?.description ?? ""
        return L("Stream Mix 2 demande le firmware \(needed) (appareil en \(firmware)).", "Stream Mix 2 requires firmware \(needed) (device is on \(firmware)).")
    }

    /// Raison pour laquelle une commande est indisponible sur cet appareil, ou `nil` si elle passe.
    public func unavailabilityReason(for command: GoXLRCommand) -> String? {
        switch command {
        case .setRouter(_, .streamMix2, _), .setSubMixOutputMix(.streamMix2, _), .setMonitorMix(.streamMix2):
            return supportsStreamMix2 ? nil : streamMix2Reason
        case .setFaderMuteFunction(_, .toStream2), .setFaderMuteFunction(_, .toStreams),
             .setCoughMuteFunction(.toStream2), .setCoughMuteFunction(.toStreams):
            return supportsStreamMix2 ? nil : streamMix2Reason
        case .setRouter(.chat, .chatMic, _):
            return L("Le moteur refuse la route Chat vers Chat Mic.", "The engine refuses the Chat to Chat Mic route.")
        case .setSubMixEnabled, .setSubMixVolume, .setSubMixLinked, .setSubMixOutputMix:
            return supportsSubmixes ? nil : L("Les submix demandent un firmware plus récent (appareil en \(firmware)).", "Submixes require a newer firmware (device is on \(firmware)).")
        case .setVodMode:
            return supportsVodMode ? nil : L("Le mode VOD n'existe pas sur cet appareil.", "VOD mode doesn't exist on this device.")
        case .setAnimationMode(.ripple) where isMini:
            return L("L'animation Ripple n'existe pas sur la GoXLR Mini.", "The Ripple animation doesn't exist on the GoXLR Mini.")
        case .setAnimationMode, .setAnimationMod1, .setAnimationMod2, .setAnimationWaterfall:
            return supportsAnimations ? nil : L("Les animations demandent un firmware plus récent (appareil en \(firmware)).", "Animations require a newer firmware (device is on \(firmware)).")
        case let .setButtonColours(button, _, _), let .setButtonOffStyle(button, _):
            return buttons.contains(button) ? nil : L("Ce bouton n'existe pas sur cet appareil.", "This button doesn't exist on this device.")
        case let .setButtonGroupColours(group, _, _), let .setButtonGroupOffStyle(group, _):
            return (isMini && group != .faderMute) ? L("Ce groupe de boutons n'existe pas sur la GoXLR Mini.", "This button group doesn't exist on the GoXLR Mini.") : nil
        case let .setSimpleColour(target, _):
            return simpleColourTargets.contains(target) ? nil : L("Cette cible de couleur n'existe pas sur cet appareil.", "This color target doesn't exist on this device.")
        case let .setShutdownCommands(list), let .setSleepCommands(list), let .setWakeCommands(list):
            return list.lazy.compactMap { unavailabilityReason(for: $0) }.first
        default:
            return nil
        }
    }
}

extension MixerStatus {
    public var capabilities: DeviceCapabilities { DeviceCapabilities(hardware: hardware) }
}
