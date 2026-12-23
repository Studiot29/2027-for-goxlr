import Foundation

// Types du moteur (vendor/goxlr-utility/types/src/lib.rs et ipc/src/lib.rs).
// La valeur brute de chaque cas est le nom exact de la variante Rust : c'est elle qui voyage en JSON.

/// Énumération du moteur, encodée en JSON par le nom de sa variante.
public protocol EngineEnum: RawRepresentable, Codable, CaseIterable, Hashable, Sendable
where RawValue == String, AllCases == [Self] {
    /// Cas pris au décodage quand le moteur envoie une variante que cette version ne connaît pas
    /// (moteur plus récent). Par défaut : le premier cas.
    static var fallback: Self { get }
}

extension EngineEnum {
    public static var fallback: Self { allCases[0] }

    /// Décodage tolérant : une variante inconnue ne fait pas échouer l'état entier. Elle devient
    /// `fallback` et elle est signalée (`DaemonStatus.decode(reportingUnknownsFrom:)`,
    /// `GoXLRStore.unknownValues`). L'état brut du magasin, lui, garde la vraie valeur.
    /// Une valeur qui n'est pas un texte reste une erreur.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if let known = Self(rawValue: raw) {
            self = known
            return
        }
        (decoder.userInfo[UnknownEngineValueLog.key] as? UnknownEngineValueLog)?.record(
            UnknownEngineValue(
                path: decoder.codingPath.map(\.stringValue), type: String(describing: Self.self),
                value: raw, replacement: Self.fallback.rawValue))
        self = Self.fallback
    }
}

/// Variante d'énumération reçue du moteur et inconnue de cette version.
public struct UnknownEngineValue: Sendable, Equatable {
    /// Chemin dans l'état, clé par clé. Sous `mixers`, la clé est un numéro de série : ne pas l'afficher
    /// (`description` la masque).
    public var path: [String]
    /// Nom de l'énumération Swift.
    public var type: String
    /// Valeur reçue.
    public var value: String
    /// Valeur brute du cas pris à la place.
    public var replacement: String
}

extension UnknownEngineValue: CustomStringConvertible {
    /// Texte affichable : le numéro de série est remplacé par « * ».
    public var description: String {
        var shown = path
        if shown.count > 1, shown[0] == "mixers" { shown[1] = "*" }
        return "\(shown.joined(separator: "/")) : « \(value) » inconnu (\(type)), lu comme « \(replacement) »"
    }
}

/// Collecteur passé au décodeur par `userInfo`.
final class UnknownEngineValueLog: @unchecked Sendable {
    static let key = CodingUserInfoKey(rawValue: "GoXLRKit.unknownEngineValues")!
    private let lock = NSLock()
    private var entries: [UnknownEngineValue] = []

    func record(_ entry: UnknownEngineValue) {
        lock.withLock { entries.append(entry) }
    }

    var values: [UnknownEngineValue] { lock.withLock { entries } }
}

public enum ChannelName: String, EngineEnum {
    case mic = "Mic"
    case lineIn = "LineIn"
    case console = "Console"
    case system = "System"
    case game = "Game"
    case chat = "Chat"
    case sample = "Sample"
    case music = "Music"
    case headphones = "Headphones"
    case micMonitor = "MicMonitor"
    case lineOut = "LineOut"

    /// Canaux d'entrée, ceux qu'on peut router (tout sauf les trois sorties). Un fader, lui,
    /// accepte n'importe quel canal, sorties comprises : le moteur ne filtre pas `SetFader`.
    public var isInput: Bool {
        switch self {
        case .headphones, .micMonitor, .lineOut: false
        default: true
        }
    }

    /// Entrée de routage correspondante (`From<ChannelName> for InputDevice`).
    public var inputDevice: InputDevice? {
        switch self {
        case .mic: .microphone
        case .lineIn: .lineIn
        case .console: .console
        case .system: .system
        case .game: .game
        case .chat: .chat
        case .sample: .samples
        case .music: .music
        case .headphones, .micMonitor, .lineOut: nil
        }
    }
}

public enum Mix: String, EngineEnum {
    case a = "A"
    case b = "B"
}

public enum SubMixChannelName: String, EngineEnum {
    case mic = "Mic"
    case lineIn = "LineIn"
    case console = "Console"
    case system = "System"
    case game = "Game"
    case chat = "Chat"
    case sample = "Sample"
    case music = "Music"
}

public enum FaderName: String, EngineEnum {
    case a = "A"
    case b = "B"
    case c = "C"
    case d = "D"

    /// Bouton de mute sous ce fader.
    public var muteButton: Button {
        switch self {
        case .a: .fader1Mute
        case .b: .fader2Mute
        case .c: .fader3Mute
        case .d: .fader4Mute
        }
    }
}

public enum OutputDevice: String, EngineEnum {
    case headphones = "Headphones"
    case broadcastMix = "BroadcastMix"
    case chatMic = "ChatMic"
    case sampler = "Sampler"
    case lineOut = "LineOut"
    case streamMix2 = "StreamMix2"
}

public enum InputDevice: String, EngineEnum {
    case microphone = "Microphone"
    case chat = "Chat"
    case music = "Music"
    case game = "Game"
    case console = "Console"
    case lineIn = "LineIn"
    case system = "System"
    case samples = "Samples"
}

public enum FaderDisplayStyle: String, EngineEnum {
    case twoColour = "TwoColour"
    case gradient = "Gradient"
    case meter = "Meter"
    case gradientMeter = "GradientMeter"
}

public enum Button: String, EngineEnum {
    // Boutons de la Mini.
    case fader1Mute = "Fader1Mute"
    case fader2Mute = "Fader2Mute"
    case fader3Mute = "Fader3Mute"
    case fader4Mute = "Fader4Mute"
    case bleep = "Bleep"
    case cough = "Cough"
    // Boutons de la grande GoXLR seulement.
    case effectSelect1 = "EffectSelect1"
    case effectSelect2 = "EffectSelect2"
    case effectSelect3 = "EffectSelect3"
    case effectSelect4 = "EffectSelect4"
    case effectSelect5 = "EffectSelect5"
    case effectSelect6 = "EffectSelect6"
    case effectFx = "EffectFx"
    case effectMegaphone = "EffectMegaphone"
    case effectRobot = "EffectRobot"
    case effectHardTune = "EffectHardTune"
    case samplerSelectA = "SamplerSelectA"
    case samplerSelectB = "SamplerSelectB"
    case samplerSelectC = "SamplerSelectC"
    case samplerTopLeft = "SamplerTopLeft"
    case samplerTopRight = "SamplerTopRight"
    case samplerBottomLeft = "SamplerBottomLeft"
    case samplerBottomRight = "SamplerBottomRight"
    case samplerClear = "SamplerClear"

    public static let miniButtons: [Button] = [.fader1Mute, .fader2Mute, .fader3Mute, .fader4Mute, .bleep, .cough]
}

public enum SimpleColourTargets: String, EngineEnum {
    case global = "Global"
    case accent = "Accent"
    case scribble1 = "Scribble1"
    case scribble2 = "Scribble2"
    case scribble3 = "Scribble3"
    case scribble4 = "Scribble4"

    public static let miniTargets: [SimpleColourTargets] = [.global, .accent]
}

public enum ButtonColourGroups: String, EngineEnum {
    case faderMute = "FaderMute"
    case effectSelector = "EffectSelector"
    case effectTypes = "EffectTypes"
}

public enum ButtonColourOffStyle: String, EngineEnum {
    case dimmed = "Dimmed"
    case colour2 = "Colour2"
    case dimmedColour2 = "DimmedColour2"
}

public enum MuteFunction: String, EngineEnum {
    case all = "All"
    case toStream = "ToStream"
    case toVoiceChat = "ToVoiceChat"
    case toPhones = "ToPhones"
    case toLineOut = "ToLineOut"
    case toStream2 = "ToStream2"
    case toStreams = "ToStreams"
}

public enum MicrophoneType: String, EngineEnum {
    case dynamic = "Dynamic"
    case condenser = "Condenser"
    case jack = "Jack"

    /// Le type « Condenser » envoie l'alimentation fantôme 48 V.
    public var hasPhantomPower: Bool { self == .condenser }
}

public enum MiniEqFrequencies: String, EngineEnum {
    case equalizer90Hz = "Equalizer90Hz"
    case equalizer250Hz = "Equalizer250Hz"
    case equalizer500Hz = "Equalizer500Hz"
    case equalizer1KHz = "Equalizer1KHz"
    case equalizer3KHz = "Equalizer3KHz"
    case equalizer8KHz = "Equalizer8KHz"
}

public enum EqFrequencies: String, EngineEnum {
    case equalizer31Hz = "Equalizer31Hz"
    case equalizer63Hz = "Equalizer63Hz"
    case equalizer125Hz = "Equalizer125Hz"
    case equalizer250Hz = "Equalizer250Hz"
    case equalizer500Hz = "Equalizer500Hz"
    case equalizer1KHz = "Equalizer1KHz"
    case equalizer2KHz = "Equalizer2KHz"
    case equalizer4KHz = "Equalizer4KHz"
    case equalizer8KHz = "Equalizer8KHz"
    case equalizer16KHz = "Equalizer16KHz"
}

public enum DisplayMode: String, EngineEnum {
    case simple = "Simple"
    case advanced = "Advanced"
}

public enum DisplayModeComponents: String, EngineEnum {
    case noiseGate = "NoiseGate"
    case equaliser = "Equaliser"
    case compressor = "Compressor"
    case eqFineTune = "EqFineTune"
}

public enum MuteState: String, EngineEnum {
    public static var fallback: MuteState { .unmuted }

    case unmuted = "Unmuted"
    /// Muet vers la cible de la fonction de mute (`MuteFunction`).
    case mutedToX = "MutedToX"
    case mutedToAll = "MutedToAll"

    public var isMuted: Bool { self != .unmuted }
}

public enum AnimationMode: String, EngineEnum {
    public static var fallback: AnimationMode { .noAnimation }

    case retroRainbow = "RetroRainbow"
    case rainbowDark = "RainbowDark"
    case rainbowBright = "RainbowBright"
    case simple = "Simple"
    /// Refusé par le moteur sur une Mini.
    case ripple = "Ripple"
    case noAnimation = "None"
}

public enum WaterfallDirection: String, EngineEnum {
    public static var fallback: WaterfallDirection { .off }

    case down = "Down"
    case up = "Up"
    case off = "Off"
}

public enum VodMode: String, EngineEnum {
    case routable = "Routable"
    case streamNoMusic = "StreamNoMusic"
}

public enum DeviceType: String, EngineEnum {
    public static var fallback: DeviceType { .unknown }

    case unknown = "Unknown"
    case full = "Full"
    case mini = "Mini"
}

public enum DriverInterface: String, EngineEnum {
    case tusb = "TUSB"
    case libusb = "LIBUSB"
}

public enum ColourWay: String, EngineEnum {
    case black = "Black"
    case white = "White"
}

public enum LogLevel: String, EngineEnum {
    public static var fallback: LogLevel { .info }

    case off = "Off"
    case error = "Error"
    case warn = "Warn"
    case info = "Info"
    case debug = "Debug"
    case trace = "Trace"
}

public enum FirmwareSource: String, EngineEnum {
    case live = "Live"
    case beta = "Beta"
}

// MARK: - Dictionnaire à clés d'énumération

/// Équivalent de `EnumMap` / `HashMap<Enum, V>` du moteur : un objet JSON dont les clés sont
/// des noms de variantes. Une clé inconnue (moteur plus récent) est ignorée au lieu de faire échouer le décodage.
public struct EnumMap<Key: EngineEnum, Value> {
    public var storage: [Key: Value]

    public init(_ storage: [Key: Value] = [:]) {
        self.storage = storage
    }

    public subscript(key: Key) -> Value? {
        get { storage[key] }
        set { storage[key] = newValue }
    }

    /// Paires dans l'ordre de déclaration de l'énumération (ordre stable pour l'affichage).
    public var ordered: [(key: Key, value: Value)] {
        Key.allCases.compactMap { key in storage[key].map { (key, $0) } }
    }
}

extension EnumMap: Sendable where Value: Sendable {}
extension EnumMap: Equatable where Value: Equatable {}

struct AnyCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

extension EnumMap: Decodable where Value: Decodable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        var storage: [Key: Value] = [:]
        for codingKey in container.allKeys {
            guard let key = Key(rawValue: codingKey.stringValue) else { continue }
            storage[key] = try container.decode(Value.self, forKey: codingKey)
        }
        self.storage = storage
    }
}

extension EnumMap: Encodable where Value: Encodable {
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        for (key, value) in storage {
            try container.encode(value, forKey: AnyCodingKey(stringValue: key.rawValue))
        }
    }
}
