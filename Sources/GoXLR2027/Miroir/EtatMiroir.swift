import GoXLRKit
import Observation
import SwiftUI

/// Ce qui est propre à l'interface Miroir : l'écran montré, l'élément choisi, les feuilles ouvertes.
/// Rien ici n'est un réglage de l'appareil.
@MainActor
@Observable
final class MiroirState {
    enum Screen: String, CaseIterable, Identifiable {
        case mix, mic, route, light, prof, set

        var id: String { rawValue }

        var title: String {
            switch self {
            case .mix: L("Mixeur", "Mixer")
            case .mic: L("Micro", "Mic")
            case .route: L("Routage", "Routing")
            case .light: L("Lumière", "Lighting")
            case .prof: L("Profils", "Profiles")
            case .set: L("Réglages", "Settings")
            }
        }

        var glyph: String {
            switch self {
            case .mix: Glyph.mixer
            case .mic: Glyph.mic
            case .route: Glyph.route
            case .light: Glyph.light
            case .prof: Glyph.profiles
            case .set: Glyph.settings
            }
        }

        /// Place de l'appareil dans la scène : décalage et échelle (table `place` de la maquette).
        var devicePlace: (x: Double, y: Double, scale: Double) {
            switch self {
            case .mix, .light: (176, 8, 1)
            case .mic: (43, 5, 0.59)
            case .route: (43, 8, 0.59)
            case .prof, .set: (24, 24, 0.66)
            }
        }
    }

    /// Élément choisi sur l'écran Mixeur.
    enum Selection: Equatable {
        case fader(FaderName)
        case cough
        case bleep
        case channel(ChannelName)
    }

    /// Élément choisi sur l'écran Lumière.
    enum LightSelection: Equatable {
        case fader(FaderName)
        case mute(FaderName)
        case cough
        case bleep
        case accent
    }

    /// Partie de l'appareil dessiné sur laquelle on a cliqué.
    enum DevicePart: Equatable {
        case fader(FaderName)
        case mute(FaderName)
        case cough
        case bleep
        case accent
        case channel(ChannelName)
    }

    enum Sheet {
        case fethead, licences
    }

    var screen = Screen.mix
    var selection = Selection.fader(.a)
    var lightSelection = LightSelection.fader(.a)
    /// Ligne en surbrillance dans la table de routage.
    var routeRow = InputDevice.microphone
    /// Sortie écoutée sur l'écran Routage.
    var listening = OutputDevice.headphones
    /// Écran Lumière : montre le bouton choisi allumé plutôt qu'éteint.
    var previewLit = false
    var menuOpen = false
    var sheet: Sheet?
    /// Dernier message de l'écran Profils.
    var note = ""

    func go(_ screen: Screen) {
        self.screen = screen
        menuOpen = false
        sheet = nil
    }

    /// Clic sur une partie de l'appareil (la fonction `pick` de la maquette).
    func pick(_ part: DevicePart, session: AppSession) {
        if screen == .light {
            switch part {
            case let .fader(f): lightSelection = .fader(f)
            case let .mute(f): lightSelection = .mute(f)
            case .cough: lightSelection = .cough
            case .bleep: lightSelection = .bleep
            case .accent: lightSelection = .accent
            case .channel: break
            }
            return
        }
        if screen == .route {
            switch part {
            case let .fader(f), let .mute(f):
                if let row = session.channel(of: f).inputDevice { routeRow = row }
                return
            default: break
            }
        }
        menuOpen = false
        switch part {
        case .accent:
            screen = .light
            lightSelection = .accent
        case let .fader(f), let .mute(f):
            screen = .mix
            selection = .fader(f)
        case .cough:
            screen = .mix
            selection = .cough
        case .bleep:
            screen = .mix
            selection = .bleep
        case let .channel(c):
            screen = .mix
            selection = .channel(c)
        }
    }

    func pick(_ jack: Jack, session: AppSession) {
        switch jack {
        case .xlr, .miniJack: go(.mic)
        case .phones: pick(.channel(.headphones), session: session)
        case .lineIn: pick(.channel(.lineIn), session: session)
        case .lineOut: pick(.channel(.lineOut), session: session)
        case .optical: pick(.channel(.console), session: session)
        case .usb: go(.set)
        }
    }

    /// Vrai si cet élément porte l'anneau de sélection sur l'appareil.
    func isSelected(_ part: DevicePart) -> Bool {
        switch screen {
        case .mix:
            switch (part, selection) {
            case let (.fader(a), .fader(b)): a == b
            case (.cough, .cough), (.bleep, .bleep): true
            default: false
            }
        case .light:
            switch (part, lightSelection) {
            case let (.fader(a), .fader(b)), let (.mute(a), .mute(b)): a == b
            case (.cough, .cough), (.bleep, .bleep), (.accent, .accent): true
            default: false
            }
        default:
            false
        }
    }
}

extension DeviceLook {
    /// L'apparence de l'appareil pour l'état courant.
    @MainActor
    init(session: AppSession, state: MiroirState, palette: Palette) {
        self.init()
        guard let mixer = session.mixer else { return }
        let lighting = mixer.lighting
        acc = palette.accRGB
        accText = palette.accTxtRGB
        secondaryText = palette.txt2RGB
        mini = state.screen.devicePlace.scale < 1
        accent = RGB(hex: lighting.simple[.accent]?.colourOne ?? "000000")
        animation = lighting.animation.supported ? lighting.animation.mode : .noAnimation
        mod1 = Double(lighting.animation.mod1)
        direction = lighting.animation.waterfallDirection

        func previewed(_ part: MiroirState.DevicePart, _ real: Bool) -> Bool {
            state.screen == .light && state.previewLit && state.isSelected(part) ? true : real
        }
        func lamp(_ button: DeviceButton, active: Bool, blink: Bool) -> Lamp {
            let light = lighting.buttons[button]
            return Lamp(
                one: RGB(hex: light?.colours.colourOne ?? "000000"), two: RGB(hex: light?.colours.colourTwo ?? "000000"),
                off: light?.offStyle ?? .dimmed, active: active, blink: blink)
        }

        for (i, fader) in FaderName.allCases.enumerated() where i < strips.count {
            let channel = session.channel(of: fader)
            let mute = session.muteState(of: fader)
            let percent = session.percent(channel)
            let light = lighting.faders[fader]
            strips[i] = Strip(
                name: channel.label, percentText: mute == .mutedToAll ? L("Coupé", "Muted") : session.percentText(channel),
                volume: percent, top: RGB(hex: light?.colours.colourOne ?? "000000"),
                bottom: RGB(hex: light?.colours.colourTwo ?? "000000"), style: light?.style ?? .twoColour, muted: mute.isMuted)
            mutes[i] = lamp(fader.muteButton, active: previewed(.mute(fader), mute.isMuted), blink: mute == .mutedToAll)
        }
        let coughState = mixer.coughButton.state
        cough = lamp(.cough, active: previewed(.cough, coughState.isMuted), blink: coughState == .mutedToAll)
        bleep = lamp(.bleep, active: previewed(.bleep, mixer.buttonDown[.bleep] ?? false), blink: false)

        let onMic = state.screen == .mic
        let jackMic = mixer.micStatus.micType == .jack
        let listening: OutputDevice? = state.screen == .route ? state.listening : nil
        hot[Jack.xlr.rawValue] = onMic && !jackMic
        hot[Jack.miniJack.rawValue] = onMic && jackMic
        hot[Jack.phones.rawValue] = listening == .headphones
        hot[Jack.lineOut.rawValue] = listening == .lineOut
        hot[Jack.usb.rawValue] = listening == .broadcastMix || listening == .chatMic || listening == .streamMix2
    }
}
