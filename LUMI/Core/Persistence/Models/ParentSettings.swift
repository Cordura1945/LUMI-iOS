import Foundation
import SwiftData

/// Einstellungen der Eltern. Es gibt genau einen Datensatz pro Gerät.
@Model
final class ParentSettings {
    /// Rohwert von `LumiVoice`
    var voiceID: String
    /// Sprechtempo als Faktor (1,0 = normal)
    var speechRate: Double
    /// Zuhör-Geduld: Schweigepause in Sekunden, bevor Lumi antwortet (VAD)
    var listeningPatienceSeconds: Double
    /// Maximale Gesprächszeit pro Tag in Minuten
    var dailyLimitMinutes: Int
    var updatedAt: Date

    init(
        voice: LumiVoice = ParentSettingsLimits.defaultVoice,
        speechRate: Double = ParentSettingsLimits.defaultSpeechRate,
        listeningPatienceSeconds: Double = ParentSettingsLimits.defaultListeningPatience,
        dailyLimitMinutes: Int = ParentSettingsLimits.defaultDailyLimitMinutes,
        updatedAt: Date = .now
    ) {
        self.voiceID = voice.rawValue
        self.speechRate = ParentSettingsLimits.clamp(speechRate, to: ParentSettingsLimits.speechRate)
        self.listeningPatienceSeconds = ParentSettingsLimits.clamp(listeningPatienceSeconds, to: ParentSettingsLimits.listeningPatience)
        self.dailyLimitMinutes = ParentSettingsLimits.clamp(dailyLimitMinutes, to: ParentSettingsLimits.dailyLimitMinutes)
        self.updatedAt = updatedAt
    }

    var voice: LumiVoice {
        LumiVoice(rawValue: voiceID) ?? ParentSettingsLimits.defaultVoice
    }
}

/// Stimmen-Auswahl für Lumi (ElevenLabs-Stimmen; die Rohwerte bleiben für gespeicherte Einstellungen gleich).
enum LumiVoice: String, CaseIterable, Identifiable, Codable {
    case bright
    case calm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bright: "Mini"
        case .calm: "Milly"
        }
    }

    var detail: String {
        switch self {
        case .bright: "Hell, hoch und fröhlich. Erzählt auch die Nest-Geschichten."
        case .calm: "Neugierig und sanft, etwas ruhiger."
        }
    }

    /// Stimme bei ElevenLabs. Mini spricht auch die Nest-Geschichten.
    var elevenLabsVoiceID: String {
        switch self {
        case .bright: "hO2yZ8lxM3axUxL8OeKX"
        case .calm: "VD1if7jDVYtAKs4P0FIY"
        }
    }
}

/// Erlaubte Bereiche und Standardwerte der Eltern-Einstellungen.
enum ParentSettingsLimits {
    static let speechRate: ClosedRange<Double> = 0.8...1.2
    static let speechRateStep: Double = 0.05
    static let listeningPatience: ClosedRange<Double> = 1.8...3.5
    static let listeningPatienceStep: Double = 0.1
    static let dailyLimitMinutes: ClosedRange<Int> = 10...90
    static let dailyLimitStep = 5

    static let defaultVoice: LumiVoice = .bright
    static let defaultSpeechRate: Double = 0.95
    static let defaultListeningPatience: Double = 2.5
    static let defaultDailyLimitMinutes = 30

    static func clamp<Value: Comparable>(_ value: Value, to range: ClosedRange<Value>) -> Value {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
