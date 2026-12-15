import Foundation
import SwiftData

/// „Zuletzt gehört“: Welche Nest-Geschichte ein Kind wann gestartet hat. Nur Titel und Datum, lokal auf dem Gerät.
@Model
final class StoryListenRecord {
    @Attribute(.unique) var id: UUID
    var childID: UUID
    var storyID: String
    var storyTitle: String
    var listenedAt: Date

    init(id: UUID = UUID(), childID: UUID, storyID: String, storyTitle: String, listenedAt: Date = .now) {
        self.id = id
        self.childID = childID
        self.storyID = storyID
        self.storyTitle = storyTitle
        self.listenedAt = listenedAt
    }
}
