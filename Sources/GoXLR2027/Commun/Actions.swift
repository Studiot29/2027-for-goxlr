import Foundation
import GoXLRKit

// Les gestes de l'interface traduits en commandes du moteur. Tout passe par `perform` ou `drag`,
// donc l'autotest peut les vérifier dans `journal` sans appareil.

extension AppSession {
    // MARK: Volumes (0 à 255 côté moteur, pour cent à l'écran)

    static func volumeKey(_ channel: ChannelName) -> String { "vol.\(channel.rawValue)" }

    /// Volume brut (0 à 255), valeur du glissement comprise.
    func rawVolume(_ channel: ChannelName) -> Double {
        live(Self.volumeKey(channel), Double(mixer?.volume(of: channel) ?? 0))
    }

    /// Volume en pour cent (0 à 100), non arrondi.
    func percent(_ channel: ChannelName) -> Double { rawVolume(channel) / 255 * 100 }

    func percentText(_ channel: ChannelName) -> String { L("\(Int(percent(channel).rounded())) %", "\(Int(percent(channel).rounded()))%") }

    func setVolume(_ channel: ChannelName, percent: Double) {
        let raw = (max(0, min(100, percent)) * 255 / 100).rounded()
        drag(Self.volumeKey(channel), raw, .setVolume(channel, UInt8(raw)))
    }

    // MARK: Faders et mutes

    func channel(of fader: FaderName) -> ChannelName { mixer?.faderStatus[fader]?.channel ?? .mic }

    func fader(of channel: ChannelName) -> FaderName? {
        FaderName.allCases.first { mixer?.faderStatus[$0]?.channel == channel }
    }

    func muteState(of fader: FaderName) -> MuteState { mixer?.faderStatus[fader]?.muteState ?? .unmuted }

    /// Appui court sur un bouton mute : coupe vers la cible, ou réactive.
    func muteTap(_ fader: FaderName) {
        perform(.setFaderMuteState(fader, muteState(of: fader).isMuted ? .unmuted : .mutedToX))
    }

    /// Appui long : coupe partout.
    func muteLongPress(_ fader: FaderName) {
        perform(.setFaderMuteState(fader, .mutedToAll))
    }

    /// Cibles de mute qui ont un sens pour ce canal (règles de la maquette).
    static func muteTargetAllowed(_ channel: ChannelName, _ target: MuteFunction) -> Bool {
        if channel == .chat && target == .toVoiceChat { return false }
        if (channel == .headphones || channel == .lineOut) && target != .all { return false }
        return true
    }

    // MARK: Micro coupé ou non

    var micMuted: Bool {
        guard let mixer else { return false }
        if mixer.coughButton.state.isMuted { return true }
        return FaderName.allCases.contains { mixer.faderStatus[$0]?.channel == .mic && mixer.faderStatus[$0]?.muteState.isMuted == true }
    }

    /// Pourquoi le bouton « Couper » de l'app ne peut rien faire, ou `nil`.
    var micToggleUnavailableReason: String? {
        guard let mixer else { return nil }
        if fader(of: .mic) != nil { return nil }
        if mixer.coughButton.isToggle { return nil }
        return L("Le micro n’est sur aucun fader et le bouton Cough est en mode maintien : seul le bouton de l’appareil peut le couper.", "The mic isn’t on any fader and the Cough button is in hold mode: only the button on the device can mute it.")
    }

    /// Bouton « Couper / Réactiver » : coupe le micro partout, ou lève toutes ses coupures.
    func toggleMic() {
        guard let mixer else { return }
        let micFaders = FaderName.allCases.filter { mixer.faderStatus[$0]?.channel == .mic }
        if micMuted {
            for fader in micFaders where muteState(of: fader).isMuted {
                perform(.setFaderMuteState(fader, .unmuted))
            }
            if mixer.coughButton.state.isMuted, mixer.coughButton.isToggle {
                perform(.setCoughMuteState(.unmuted))
            }
        } else if let fader = micFaders.first {
            perform(.setFaderMuteState(fader, .mutedToAll))
        } else if mixer.coughButton.isToggle {
            perform(.setCoughMuteState(.mutedToAll))
        } else if let reason = micToggleUnavailableReason {
            report(reason)
        }
    }

    // MARK: Cough

    /// Le moteur refuse `SetCoughMuteState` quand le bouton est en mode maintien.
    var coughPressUnavailableReason: String? {
        guard let mixer, !mixer.coughButton.isToggle else { return nil }
        return L("En mode maintien, seul le bouton de l’appareil coupe le micro.", "In hold mode, only the button on the device mutes the mic.")
    }

    func coughTap() {
        guard let mixer, mixer.coughButton.isToggle else { return }
        perform(.setCoughMuteState(mixer.coughButton.state.isMuted ? .unmuted : .mutedToX))
    }

    func coughLongPress() {
        guard let mixer, mixer.coughButton.isToggle else { return }
        perform(.setCoughMuteState(.mutedToAll))
    }

    // MARK: Micro

    func eqGain(_ band: MiniEqFrequencies) -> Double {
        live("eq.g.\(band.rawValue)", Double(mixer?.micStatus.equaliserMini.gain[band] ?? 0))
    }

    func eqFrequency(_ band: MiniEqFrequencies) -> Double {
        live("eq.f.\(band.rawValue)", mixer?.micStatus.equaliserMini.frequency[band] ?? band.nominalFrequency)
    }

    func setEqGain(_ band: MiniEqFrequencies, _ gain: Double) {
        let range = EngineRanges.equaliserGain
        let value = max(Double(range.lowerBound), min(Double(range.upperBound), gain.rounded()))
        guard value != eqGain(band) else { return }
        drag("eq.g.\(band.rawValue)", value, .setEqMiniGain(band, Int8(value)))
    }

    func setEqFrequency(_ band: MiniEqFrequencies, _ hertz: Double) {
        let range = band.frequencyRange
        let value = max(range.lowerBound, min(range.upperBound, hertz.rounded()))
        guard value != eqFrequency(band) else { return }
        drag("eq.f.\(band.rawValue)", value, .setEqMiniFreq(band, value))
    }

    /// « Mettre à plat » : remet à 0 dB les bandes qui ne le sont pas.
    func flattenEqualiser() {
        for band in MiniEqFrequencies.allCases where eqGain(band) != 0 {
            perform(.setEqMiniGain(band, 0))
        }
    }

    // MARK: Lumière

    /// Copie le style et les couleurs d'un fader sur les quatre.
    func applyFaderLightToAll(from fader: FaderName) {
        guard let light = mixer?.lighting.faders[fader] else { return }
        perform(.setAllFaderDisplayStyle(light.style))
        perform(.setAllFaderColours(light.colours.colourOne, light.colours.colourTwo))
    }

    /// Copie les couleurs et le style éteint d'un bouton sur tous les boutons de l'appareil.
    func applyButtonLightToAll(from button: DeviceButton) {
        guard let mixer, let light = mixer.lighting.buttons[button] else { return }
        for other in mixer.capabilities.buttons where other != button {
            perform(.setButtonColours(other, light.colours.colourOne, light.colours.colourTwo))
            perform(.setButtonOffStyle(other, light.offStyle))
        }
    }

    /// Pose la couleur d'accent comme seconde couleur des faders et des boutons.
    func applyAccentToAll() {
        guard let mixer, let accent = mixer.lighting.simple[.accent]?.colourOne else { return }
        for fader in FaderName.allCases {
            guard let light = mixer.lighting.faders[fader], light.colours.colourTwo != accent else { continue }
            perform(.setFaderColours(fader, light.colours.colourOne, accent))
        }
        for button in mixer.capabilities.buttons {
            guard let light = mixer.lighting.buttons[button], light.colours.colourTwo != accent else { continue }
            perform(.setButtonColours(button, light.colours.colourOne, accent))
        }
    }

    // MARK: Curseurs à valeur entière

    /// Valeur à afficher d'un réglage entier (celle du glissement en cours, sinon la vraie).
    func level(_ key: String, _ real: some BinaryInteger) -> Double { live(key, Double(real)) }

    // MARK: Sous-mixages

    var submixEnabled: Bool { mixer?.levels.submix != nil }

    /// Volume du mix B d'un canal, en pour cent ; `nil` si les sous-mixages sont coupés ou si
    /// le canal n'en a pas (sorties).
    func submixPercent(_ channel: ChannelName) -> Double? {
        guard let name = SubMixChannelName(rawValue: channel.rawValue),
              let submix = mixer?.levels.submix?.inputs[name] else { return nil }
        return live("sub.\(channel.rawValue)", Double(submix.volume)) / 255 * 100
    }

    func submixLinked(_ channel: ChannelName) -> Bool {
        guard let name = SubMixChannelName(rawValue: channel.rawValue) else { return false }
        return mixer?.levels.submix?.inputs[name]?.linked ?? false
    }

    func setSubmix(_ channel: ChannelName, percent: Double) {
        let raw = (max(0, min(100, percent)) * 255 / 100).rounded()
        drag("sub.\(channel.rawValue)", raw, .setSubMixVolume(channel, UInt8(raw)))
    }

    // MARK: Profils

    /// Enregistre le profil courant sous « nom (copie) ». Renvoie le message à montrer.
    func duplicateProfile() -> String {
        guard let name = mixer?.profileName else { return "" }
        let copy = name + L(" (copie)", " (copy)")
        if profiles.contains(copy) { return L("« \(copy) » existe déjà", "“\(copy)” already exists") }
        perform(.saveProfileAs(copy))
        return L("« \(copy) » créé", "“\(copy)” created")
    }

    func duplicateMicProfile() -> String {
        guard let name = mixer?.micProfileName else { return "" }
        let copy = name + L(" (copie)", " (copy)")
        if micProfiles.contains(copy) { return L("« \(copy) » existe déjà", "“\(copy)” already exists") }
        perform(.saveMicProfileAs(copy))
        return L("« \(copy) » créé", "“\(copy)” created")
    }
}
