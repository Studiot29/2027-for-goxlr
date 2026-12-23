import Foundation
import GoXLRKit

// Noms et formats affichés (textes de la maquette).

extension ChannelName {
    var label: String {
        switch self {
        case .mic: "Mic"
        case .lineIn: "Line In"
        case .console: "Console"
        case .system: "System"
        case .game: "Game"
        case .chat: "Chat"
        case .sample: "Sample"
        case .music: "Music"
        case .headphones: "Headphones"
        case .micMonitor: "Mic Monitor"
        case .lineOut: "Line Out"
        }
    }
}

extension InputDevice {
    var label: String {
        switch self {
        case .microphone: "Microphone"
        case .chat: "Chat"
        case .music: "Music"
        case .game: "Game"
        case .console: "Console"
        case .lineIn: "Line In"
        case .system: "System"
        case .samples: "Samples"
        }
    }

    var glyph: String {
        switch self {
        case .microphone: Glyph.mic
        case .chat: Glyph.chat
        case .music: Glyph.music
        case .game: Glyph.game
        case .console: Glyph.console
        case .lineIn: Glyph.lineIn
        case .system: Glyph.system
        case .samples: Glyph.samples
        }
    }
}

extension MuteFunction {
    var label: String {
        switch self {
        case .all: L("Tout", "All")
        case .toStream: "Stream"
        case .toVoiceChat: L("Chat vocal", "Voice chat")
        case .toPhones: L("Casque", "Headphones")
        case .toLineOut: "Line Out"
        case .toStream2: "Stream 2"
        case .toStreams: L("Les deux streams", "Both streams")
        }
    }
}

extension FaderName {
    var letter: String { rawValue }
    var index: Int { FaderName.allCases.firstIndex(of: self) ?? 0 }
}

extension MiniEqFrequencies {
    var label: String {
        switch self {
        case .equalizer90Hz: "90 Hz"
        case .equalizer250Hz: "250 Hz"
        case .equalizer500Hz: "500 Hz"
        case .equalizer1KHz: "1 kHz"
        case .equalizer3KHz: "3 kHz"
        case .equalizer8KHz: "8 kHz"
        }
    }
}

enum Fmt {
    /// Nombre sans zéro inutile : virgule décimale en français, point en anglais.
    static func fr(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        let text = rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
        return L(text.replacingOccurrences(of: ".", with: ","), text)
    }

    static func hz(_ f: Double) -> String {
        f >= 1000 ? fr((f / 100).rounded() / 10) + " kHz" : "\(Int(f.rounded())) Hz"
    }

    static func ms(_ v: Double) -> String {
        v >= 1000 ? fr(v / 1000) + " s" : "\(Int(v.rounded())) ms"
    }

    static func db(_ v: Double) -> String {
        let n = Int(v.rounded())
        return (n > 0 ? "+" : n < 0 ? "−" : "") + "\(abs(n)) dB"
    }
}

// MARK: - Sorties (routage)

extension OutputDevice {
    /// Les cinq sorties de la table, dans l'ordre de la maquette.
    static let routed: [OutputDevice] = [.headphones, .broadcastMix, .lineOut, .chatMic, .streamMix2]

    var label: String {
        switch self {
        case .headphones: L("Casque", "Headphones")
        case .broadcastMix: "Broadcast Mix"
        case .lineOut: "Line Out"
        case .chatMic: "Chat Mic"
        case .streamMix2: "Stream Mix 2"
        case .sampler: "Sampler"
        }
    }

    var caption: String {
        switch self {
        case .headphones: L("Dans vos oreilles", "In your ears")
        case .broadcastMix: L("Le direct", "The live stream")
        case .lineOut: L("La prise de sortie", "The output jack")
        case .chatMic: L("Ce qu’entend le vocal", "What voice chat hears")
        case .streamMix2: L("Second direct", "Second stream")
        case .sampler: L("L’enregistrement des samples", "Sample recording")
        }
    }

    var heardTitle: String {
        switch self {
        case .headphones: L("Dans le casque", "In the headphones")
        case .broadcastMix: L("Dans le Broadcast Mix", "In the Broadcast Mix")
        case .lineOut: L("Sur la sortie Line Out", "On the Line Out output")
        case .chatMic: L("Envoyé au chat vocal", "Sent to voice chat")
        case .streamMix2: L("Dans le Stream Mix 2", "In Stream Mix 2")
        case .sampler: L("Dans le sampler", "In the sampler")
        }
    }

    var glyph: String {
        switch self {
        case .headphones: Glyph.headphones
        case .broadcastMix: Glyph.broadcast
        case .lineOut: Glyph.lineOut
        case .chatMic: Glyph.chat
        case .streamMix2: Glyph.stream2
        case .sampler: Glyph.samples
        }
    }
}

extension AppSession {
    /// Pourquoi une sortie n'existe pas sur cet appareil (Stream Mix 2 sur un vieux firmware), ou `nil`.
    func outputUnavailableReason(_ output: OutputDevice) -> String? {
        reason(for: .setRouter(.microphone, output, true))
    }
}
