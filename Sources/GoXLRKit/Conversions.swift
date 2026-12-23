import Foundation

// Le moteur (comme l'appareil) ne manipule pas des millisecondes ni des ratios mais une
// POSITION dans une liste fixe. Les tables ci-dessous reprennent l'ordre exact des énumérations
// `CompressorRatio`, `GateTimes`, `CompressorAttackTime` et `CompressorReleaseTime`
// de vendor/goxlr-utility/types/src/lib.rs. En JSON, ces valeurs sont des nombres (serde_repr).

/// Valeur du moteur exprimée par sa position dans une table fixe.
public protocol IndexedValue: Codable, Hashable, Sendable, Comparable {
    /// Vraies valeurs, dans l'ordre des positions.
    static var table: [Double] { get }
    var index: UInt8 { get }
    /// Position ramenée dans la table : une position trop grande devient la dernière. Les types de
    /// ce paquet passent par `clampedIndex(_:)` ; `init?(index:)` refuse au lieu de ramener.
    init(uncheckedIndex: UInt8)
}

extension IndexedValue {
    /// Position ramenée dans la table (la dernière si `index` la dépasse). À utiliser dans
    /// `init(uncheckedIndex:)` pour que `value` ne sorte jamais de la table.
    public static func clampedIndex(_ index: UInt8) -> UInt8 {
        UInt8(min(Int(index), max(table.count - 1, 0)))
    }

    /// Nombre de positions.
    public static var count: Int { table.count }

    /// Toutes les positions, dans l'ordre.
    public static var allValues: [Self] { (0..<table.count).map { Self(uncheckedIndex: UInt8($0)) } }

    /// `nil` si la position sort de la table.
    public init?(index: Int) {
        guard Self.table.indices.contains(index) else { return nil }
        self.init(uncheckedIndex: UInt8(index))
    }

    /// Position dont la vraie valeur est la plus proche de `value`.
    public init(nearest value: Double) {
        var best = 0
        for (i, candidate) in Self.table.enumerated() where abs(candidate - value) < abs(Self.table[best] - value) {
            best = i
        }
        self.init(uncheckedIndex: UInt8(best))
    }

    /// Vraie valeur de cette position.
    public var value: Double { Self.table[min(Int(index), Self.table.count - 1)] }

    public static func < (a: Self, b: Self) -> Bool { a.index < b.index }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(Int.self)
        guard let value = Self(index: raw) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Position \(raw) hors de la table de \(Self.self)")
        }
        self = value
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(index)
    }
}

/// Ratio du compresseur : position 0 = 1:1 … position 14 = 64:1.
public struct CompressorRatio: IndexedValue {
    public static let table: [Double] = [1.0, 1.1, 1.2, 1.4, 1.6, 1.8, 2.0, 2.5, 3.2, 4.0, 5.6, 8.0, 16.0, 32.0, 64.0]
    public let index: UInt8
    public init(uncheckedIndex: UInt8) { index = Self.clampedIndex(uncheckedIndex) }

    /// Ratio « x:1 ».
    public var ratio: Double { value }
}

/// Attaque du compresseur, en millisecondes : position 0 = 0 ms (0,001 ms en réalité) … 19 = 40 ms.
public struct CompressorAttackTime: IndexedValue {
    public static let table: [Double] = [0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 16, 18, 20, 23, 26, 30, 35, 40]
    public let index: UInt8
    public init(uncheckedIndex: UInt8) { index = Self.clampedIndex(uncheckedIndex) }

    public var milliseconds: Double { value }
}

/// Relâchement du compresseur, en millisecondes : position 0 = « 0 ms » (15 ms en réalité,
/// d'après le commentaire du moteur) … 19 = 3000 ms.
public struct CompressorReleaseTime: IndexedValue {
    public static let table: [Double] = [
        0, 15, 25, 35, 45, 55, 65, 75, 85, 100, 115, 140, 170, 230, 340, 680, 1000, 1500, 2000, 3000,
    ]
    public let index: UInt8
    public init(uncheckedIndex: UInt8) { index = Self.clampedIndex(uncheckedIndex) }

    public var milliseconds: Double { value }
}

/// Attaque et relâchement du gate, en millisecondes : 46 positions, de 10 ms à 2000 ms.
public struct GateTimes: IndexedValue {
    public static let table: [Double] =
        Array(stride(from: 10.0, through: 200.0, by: 10.0)) // positions 0 à 19
        + stride(from: 250.0, through: 1000.0, by: 50.0)  // positions 20 à 35
        + stride(from: 1100.0, through: 2000.0, by: 100.0) // positions 36 à 45
    public let index: UInt8
    public init(uncheckedIndex: UInt8) { index = Self.clampedIndex(uncheckedIndex) }

    public var milliseconds: Double { value }
}

// MARK: - Bornes acceptées par le moteur (vendor/goxlr-utility/profile/src/microphone/*.rs)

public enum EngineRanges {
    /// Volume d'un canal (`SetVolume`) : octet entier.
    public static let volume: ClosedRange<Int> = 0...255
    /// Gain du micro en dB (`SetMicrophoneGain`).
    public static let microphoneGain: ClosedRange<Int> = 0...72
    /// Seuil du gate en dB.
    public static let gateThreshold: ClosedRange<Int> = -59...0
    /// Atténuation du gate en %.
    public static let gateAttenuation: ClosedRange<Int> = 0...100
    /// Seuil du compresseur en dB.
    public static let compressorThreshold: ClosedRange<Int> = -40...0
    /// Gain de rattrapage du compresseur en dB.
    public static let compressorMakeupGain: ClosedRange<Int> = -6...24
    /// Gain d'une bande d'égaliseur en dB.
    public static let equaliserGain: ClosedRange<Int> = -9...9
    /// Dé-esseur en %.
    public static let deEsser: ClosedRange<Int> = 0...100
    /// Volume du bip en dB. Le moteur accepte −36 à 0 (son message d'erreur dit « −34 »).
    public static let bleepVolume: ClosedRange<Int> = -36...0
}

extension MiniEqFrequencies {
    /// Fréquence nominale de la bande, en Hz.
    public var nominalFrequency: Double {
        switch self {
        case .equalizer90Hz: 90
        case .equalizer250Hz: 250
        case .equalizer500Hz: 500
        case .equalizer1KHz: 1000
        case .equalizer3KHz: 3000
        case .equalizer8KHz: 8000
        }
    }

    /// Plage de fréquence acceptée pour cette bande, en Hz. Sur la Mini la fréquence voyage
    /// en vrais hertz, sans table de positions.
    public var frequencyRange: ClosedRange<Double> {
        switch self {
        case .equalizer90Hz: 30...90
        case .equalizer250Hz: 100...300
        case .equalizer500Hz: 310...800
        case .equalizer1KHz: 800...2500
        case .equalizer3KHz: 2600...5000
        case .equalizer8KHz: 5100...18000
        }
    }
}

extension EqFrequencies {
    /// Fréquence nominale de la bande, en Hz (valeurs par défaut du moteur).
    public var nominalFrequency: Double {
        switch self {
        case .equalizer31Hz: 31.5
        case .equalizer63Hz: 63
        case .equalizer125Hz: 125
        case .equalizer250Hz: 250
        case .equalizer500Hz: 500
        case .equalizer1KHz: 1000
        case .equalizer2KHz: 2000
        case .equalizer4KHz: 4000
        case .equalizer8KHz: 8000
        case .equalizer16KHz: 16000
        }
    }
}

/// Fréquences de l'égaliseur 10 bandes (grande GoXLR) : l'appareil reçoit une position sur une
/// échelle logarithmique de 24 pas par octave à partir de 20 Hz (`freq_value` du moteur).
public enum EqualiserFrequencyScale {
    /// Position envoyée à l'appareil pour une fréquence en Hz : `round(24 × log2(f / 20))`.
    public static func position(forFrequency hertz: Double) -> Int {
        Int((24 * log2(hertz / 20)).rounded())
    }

    /// Fréquence en Hz d'une position : `20 × 2^(position / 24)`.
    public static func frequency(atPosition position: Int) -> Double {
        20 * pow(2, Double(position) / 24)
    }
}

/// Couleur du moteur : six chiffres hexadécimaux « RRGGBB », sans dièse.
public enum EngineColour {
    public static func isValid(_ text: String) -> Bool {
        text.utf8.count == 6 && text.utf8.allSatisfy { byte in
            (0x30...0x39).contains(byte) || (0x41...0x46).contains(byte) || (0x61...0x66).contains(byte)
        }
    }
}
