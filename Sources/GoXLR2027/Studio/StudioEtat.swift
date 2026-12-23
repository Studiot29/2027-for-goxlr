import GoXLRKit
import Observation
import SwiftUI

/// Ce qui est propre à l'interface Studio : la section montrée, le menu ouvert, les choix d'écran.
/// Rien ici n'est un réglage de l'appareil.
@MainActor
@Observable
final class StudioState {
    enum Screen: String, CaseIterable, Identifiable {
        case mix, mic, route, light, prof, set

        var id: String { rawValue }

        var title: String {
            switch self {
            case .mix: L("Mixeur", "Mixer")
            case .mic: L("Micro", "Mic")
            case .route: L("Routage", "Routing")
            case .light: L("Éclairage", "Lighting")
            case .prof: L("Profils", "Profiles")
            case .set: L("Réglages", "Settings")
            }
        }

        var glyph: String {
            switch self {
            case .mix: SGlyph.mix
            case .mic: SGlyph.mic
            case .route: SGlyph.route
            case .light: SGlyph.light
            case .prof: SGlyph.profiles
            case .set: SGlyph.settings
            }
        }
    }

    /// Geste que le bouton « Couper » d'une tranche reproduit : l'appui court ou l'appui long de l'appareil.
    enum MuteMode: Equatable {
        case press, long
    }

    /// Élément choisi sur l'écran Éclairage.
    enum LightSelection: Equatable {
        case fader(FaderName)
        case button(DeviceButton)
    }

    enum MenuKind: Equatable {
        case source(FaderName)
        case target(FaderName)
        case coughTarget
        case profile
        case micProfile
    }

    /// Menu ouvert et rectangle du bouton qui l'a ouvert (repère de la scène).
    struct MenuRequest: Equatable {
        var kind: MenuKind
        var anchor: CGRect
    }

    /// Une ligne de menu. `action` envoie la commande ; le menu se ferme ensuite.
    struct MenuItem: Identifiable {
        let id: Int
        var label: String
        var checked = false
        var dot: Color?
        var trailing = ""
        var disabledReason: String?
        var action: @MainActor () -> Void
    }

    var screen = Screen.mix
    var menu: MenuRequest?
    /// Panneau rapide (celui de la barre de menus dans la maquette).
    var panel = false
    /// Feuille « Licences ».
    var sheet = false
    private(set) var toast = ""
    var muteMode: [FaderName: MuteMode] = [:]
    /// Bande d'égaliseur choisie.
    var eqBand = MiniEqFrequencies.equalizer90Hz
    var lightSelection = LightSelection.fader(.a)
    /// Sortie détaillée sur l'écran Routage.
    var routeOutput = OutputDevice.broadcastMix

    @ObservationIgnored private var toastTask: Task<Void, Never>?

    func go(_ screen: Screen) {
        self.screen = screen
        menu = nil
        panel = false
        sheet = false
    }

    func mode(of fader: FaderName) -> MuteMode { muteMode[fader] ?? .press }

    /// Message court en bas de la fenêtre (1,8 s).
    func say(_ message: String) {
        guard !message.isEmpty else { return }
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1800))
            guard !Task.isCancelled else { return }
            self?.toast = ""
        }
    }

    func closeOverlays() {
        menu = nil
        panel = false
        sheet = false
    }

    // MARK: Menus

    /// Lignes du menu ouvert, avec leur commande.
    func menuItems(_ kind: MenuKind, session: AppSession) -> [MenuItem] {
        let targets = session.capabilities?.muteFunctions ?? [.all, .toStream, .toVoiceChat, .toPhones, .toLineOut]
        switch kind {
        case let .source(fader):
            let current = session.channel(of: fader)
            return ChannelName.studioOrder.enumerated().map { index, channel in
                let other = session.fader(of: channel)
                return MenuItem(
                    id: index, label: channel.studioName, checked: channel == current, dot: channel.studioColour,
                    trailing: other != nil && other != fader ? other?.letter ?? "" : ""
                ) {
                    guard channel != current else { return }
                    session.perform(.setFader(fader, channel))
                }
            }
        case let .target(fader):
            let channel = session.channel(of: fader)
            let current = session.mixer?.faderStatus[fader]?.muteType ?? .all
            return targets.enumerated().map { index, function in
                let allowed = AppSession.muteTargetAllowed(channel, function)
                let reason = allowed
                    ? session.reason(for: .setFaderMuteFunction(fader, function))
                    : channel == .chat ? L("Le chat ne peut pas être coupé vers lui-même", "Chat can’t be muted to itself") : L("Cette voie se coupe seulement partout", "This channel can only be muted everywhere")
                return MenuItem(id: index, label: function.label, checked: function == current, disabledReason: reason) {
                    session.perform(.setFaderMuteFunction(fader, function))
                }
            }
        case .coughTarget:
            let current = session.mixer?.coughButton.muteType ?? .all
            return targets.enumerated().map { index, function in
                MenuItem(
                    id: index, label: function.label, checked: function == current,
                    disabledReason: session.reason(for: .setCoughMuteFunction(function))
                ) {
                    session.perform(.setCoughMuteFunction(function))
                }
            }
        case .profile:
            let current = session.mixer?.profileName ?? ""
            return session.profiles.enumerated().map { index, name in
                MenuItem(id: index, label: name, checked: name == current) { [weak self] in
                    session.perform(.loadProfile(name, true))
                    if session.isLive { self?.say(L("Profil chargé : \(name)", "Profile loaded: \(name)")) }
                }
            }
        case .micProfile:
            let current = session.mixer?.micProfileName ?? ""
            return session.micProfiles.enumerated().map { index, name in
                MenuItem(id: index, label: name, checked: name == current) { [weak self] in
                    session.perform(.loadMicProfile(name, true))
                    if session.isLive { self?.say(L("Profil micro chargé : \(name)", "Mic profile loaded: \(name)")) }
                }
            }
        }
    }

    /// Choisit une ligne du menu ouvert par son libellé (clic, et autotest).
    func pick(_ label: String, in kind: MenuKind, session: AppSession) {
        menu = nil
        guard let item = menuItems(kind, session: session).first(where: { $0.label == label }), item.disabledReason == nil else { return }
        item.action()
    }

    /// Place du menu dans la scène (règle `openMenu` de la maquette) : sous le bouton, ou au-dessus s'il déborde.
    static func menuFrame(anchor: CGRect, count: Int) -> CGRect {
        let width = max(anchor.width, 196)
        let height = Double(count) * 32 + 12
        let x = max(8, min(1272 - width, anchor.minX))
        var y = anchor.maxY + 4
        if y + height > 792 { y = max(8, anchor.minY - height - 4) }
        return CGRect(x: x.rounded(), y: y.rounded(), width: width.rounded(), height: min(height, 784))
    }
}

// MARK: - Gestes de Studio traduits en commandes

/// Niveau du micro suivi à travers la chaîne. Seul `input` est mesuré ; la suite est calculée par
/// l'app avec les réglages du gate et du compresseur.
struct SignalEstimate: Equatable {
    var input: Double
    var gateOpen: Bool
    var afterGate: Double
    var reduction: Double
    var afterCompressor: Double
    var output: Double
}

extension AppSession {
    /// Niveau du micro en dB (−60 à 0).
    var micLevelDb: Double { micLevel * 60 - 60 }

    /// Table `GATE_ATTENUATION` du moteur (daemon/src/mic_profile.rs) : le pour cent devient des dB.
    static let gateAttenuationTable: [Double] = [
        -6, -7, -8, -9, -10, -11, -12, -13, -14, -15, -16, -17, -18, -19, -20, -21, -22, -23, -24, -25,
        -26, -27, -28, -30, -32, -61,
    ]

    /// Même calcul que le moteur (`index = pour cent × 0,24` en simple précision ; 100 % = −61 dB).
    static func gateAttenuationDb(percent: Double) -> Double {
        let value = max(0, min(100, percent.rounded()))
        return value > 99 ? gateAttenuationTable[25] : gateAttenuationTable[min(24, Int(Float(value) * 0.24))]
    }

    /// Pour cent le plus bas qui donne la ligne `index` de la table. La ligne 24 (−32 dB) n'est
    /// atteinte par aucun pour cent : elle rend 100 %, comme la dernière.
    static func gateAttenuationPercent(tableIndex index: Int) -> Double {
        let wanted = gateAttenuationTable[max(0, min(25, index))]
        return Double((0...99).first { gateAttenuationDb(percent: Double($0)) == wanted } ?? 100)
    }

    func signalEstimate() -> SignalEstimate {
        let level = micLevelDb
        guard let mic = mixer?.micStatus else {
            return SignalEstimate(input: level, gateOpen: true, afterGate: level, reduction: 0, afterCompressor: level, output: level)
        }
        let gate = mic.noiseGate
        let open = !gate.enabled || level >= Double(gate.threshold)
        let afterGate = open ? level : level + Self.gateAttenuationDb(percent: Double(gate.attenuation))
        let threshold = Double(mic.compressor.threshold)
        let ratio = mic.compressor.ratio.ratio
        let reduction = afterGate > threshold ? (afterGate - threshold) * (1 - 1 / ratio) : 0
        let squashed = afterGate - reduction
        return SignalEstimate(
            input: level, gateOpen: open, afterGate: afterGate, reduction: reduction, afterCompressor: squashed,
            output: min(0, squashed + Double(mic.compressor.makeupGain)))
    }

    /// Sorties coupées par une cible de mute ; `nil` : toutes.
    static func outputs(cutBy function: MuteFunction) -> [OutputDevice]? {
        switch function {
        case .all: nil
        case .toStream: [.broadcastMix]
        case .toVoiceChat: [.chatMic]
        case .toPhones: [.headphones]
        case .toLineOut: [.lineOut]
        case .toStream2: [.streamMix2]
        case .toStreams: [.broadcastMix, .streamMix2]
        }
    }

    private static func cuts(_ state: MuteState, _ function: MuteFunction, _ output: OutputDevice) -> Bool {
        switch state {
        case .unmuted: false
        case .mutedToAll: true
        case .mutedToX: outputs(cutBy: function)?.contains(output) ?? true
        }
    }

    /// Vrai si la voie est coupée quelque part (mute de son fader, ou cough pour le micro).
    func channelMuted(_ channel: ChannelName) -> Bool {
        guard let mixer else { return false }
        if channel == .mic, mixer.coughButton.state.isMuted { return true }
        return FaderName.allCases.contains { mixer.faderStatus[$0]?.channel == channel && mixer.faderStatus[$0]?.muteState.isMuted == true }
    }

    /// Vrai si cette entrée n'arrive plus à cette sortie à cause d'un mute.
    func isCut(_ input: InputDevice, to output: OutputDevice) -> Bool {
        guard let mixer else { return false }
        let channel = input.channel
        for fader in FaderName.allCases {
            guard let status = mixer.faderStatus[fader], status.channel == channel else { continue }
            if Self.cuts(status.muteState, status.muteType, output) { return true }
        }
        if channel == .mic, Self.cuts(mixer.coughButton.state, mixer.coughButton.muteType, output) { return true }
        // Réglage « le mute du chat coupe aussi le micro du chat ».
        if input == .microphone, output == .chatMic, mixer.settings.vcMuteAlsoMuteCm {
            for fader in FaderName.allCases {
                guard let status = mixer.faderStatus[fader], status.channel == .chat else { continue }
                if Self.cuts(status.muteState, status.muteType, .chatMic) { return true }
            }
        }
        return false
    }

    /// Bouton « Couper » en mode « Appui long », une fois la durée tenue : coupe partout, ou réactive.
    func holdMute(_ fader: FaderName) {
        perform(.setFaderMuteState(fader, muteState(of: fader).isMuted ? .unmuted : .mutedToAll))
    }

    /// Pourquoi cette case de routage ne se change pas, ou `nil`.
    func routeBlockReason(_ input: InputDevice, _ output: OutputDevice) -> String? {
        if input == .chat, output == .chatMic { return L("Le chat ne peut pas être renvoyé au chat", "Chat can’t be sent back to chat") }
        return reason(for: .setRouter(input, output, true))
    }

    func toggleRoute(_ input: InputDevice, _ output: OutputDevice) {
        perform(.setRouter(input, output, !(mixer?.isRouted(input, to: output) ?? false)))
    }

    /// Entrées qui arrivent à une sortie.
    func inputs(routedTo output: OutputDevice) -> [InputDevice] {
        InputDevice.allCases.filter { routeBlockReason($0, output) == nil && mixer?.isRouted($0, to: output) == true }
    }

    func setBleep(_ db: Double) {
        let range = EngineRanges.bleepVolume
        let value = max(Double(range.lowerBound), min(Double(range.upperBound), db.rounded()))
        drag("bleep", value, .setSwearButtonVolume(Int8(value)))
    }

    /// Préréglage FetHead : le type Condenser envoie les 24 V dont le préampli a besoin.
    func applyFetHead() {
        perform(.setMicrophoneType(.condenser))
    }

    func setGateThreshold(_ db: Double) {
        let range = EngineRanges.gateThreshold
        let value = max(Double(range.lowerBound), min(Double(range.upperBound), db.rounded()))
        drag("gate.thr", value, .setGateThreshold(Int8(value)))
    }

    func setGateAttenuation(_ percent: Double) {
        let value = max(0, min(100, percent.rounded()))
        drag("gate.att", value, .setGateAttenuation(UInt8(value)))
    }

    func setCompressorThreshold(_ db: Double) {
        let range = EngineRanges.compressorThreshold
        let value = max(Double(range.lowerBound), min(Double(range.upperBound), db.rounded()))
        drag("comp.thr", value, .setCompressorThreshold(Int8(value)))
    }

    func setCompressorRatio(index: Double) {
        let value = max(0, min(Double(CompressorRatio.count - 1), index.rounded()))
        drag("comp.ratio", value, .setCompressorRatio(CompressorRatio(uncheckedIndex: UInt8(value))))
    }
}
