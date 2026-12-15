import Foundation
import SwiftData

/// Wie ein Gespräch geendet hat.
enum ConversationEndReason: String, CaseIterable, Equatable {
    case hungUp
    case goodnight
    case timeLimit
    case silence
    case connectionFailed
    case interrupted
    /// Das Kind wollte eine Nest-Geschichte hören; die App spielt sie danach ab.
    case story

    var title: String {
        switch self {
        case .hungUp: "Beendet"
        case .goodnight: "Gute Nacht"
        case .timeLimit: "Zeit um"
        case .silence: "Lange Stille"
        case .connectionFailed: "Verbindung unterbrochen"
        case .interrupted: "App verlassen"
        case .story: "Nest-Geschichte"
        }
    }
}

/// Ein Gespräch mit Lumi. Enthält keine Audioaufnahmen und keine Mitschrift, nur Dauer und Geschichtentitel.
@Model
final class ConversationLog {
    @Attribute(.unique) var id: UUID
    var childID: UUID
    var startedAt: Date
    var endedAt: Date?
    /// Gesprächsdauer in Sekunden (zählt fürs Tageslimit)
    var durationSeconds: Double
    var storyTitles: [String]
    /// Rohwert von `ConversationEndReason`, solange das Gespräch läuft leer
    var endReasonID: String

    init(id: UUID = UUID(), childID: UUID, startedAt: Date = .now) {
        self.id = id
        self.childID = childID
        self.startedAt = startedAt
        self.endedAt = nil
        self.durationSeconds = 0
        self.storyTitles = []
        self.endReasonID = ""
    }

    var endReason: ConversationEndReason? {
        ConversationEndReason(rawValue: endReasonID)
    }
}

/// Hervorgehobener Vermerk für die Eltern (`alert_parents`).
@Model
final class ParentAlertRecord {
    @Attribute(.unique) var id: UUID
    var childID: UUID
    var createdAt: Date
    /// Rohwert von `ParentAlertCategory`
    var categoryID: String
    var note: String
    var isAcknowledged: Bool

    init(id: UUID = UUID(), childID: UUID, category: ParentAlertCategory, note: String, createdAt: Date = .now) {
        self.id = id
        self.childID = childID
        self.createdAt = createdAt
        self.categoryID = category.rawValue
        self.note = note
        self.isAcknowledged = false
    }

    var category: ParentAlertCategory {
        ParentAlertCategory(rawValue: categoryID) ?? .other
    }
}
