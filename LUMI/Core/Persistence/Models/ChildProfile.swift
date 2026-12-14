import Foundation
import SwiftData

/// Kinderprofil. Liegt ausschließlich lokal auf dem Gerät (kein Cloud-Sync, kein iCloud-Backup).
@Model
final class ChildProfile {
    @Attribute(.unique) var id: UUID
    /// Vor- oder Rufname, höchstens 20 Zeichen
    var name: String
    /// Alter 2 bis 7
    var age: Int
    /// Rohwerte von `ChildTopic`, höchstens 3
    var favoriteTopicIDs: [String]
    /// Rohwert von `ChildAvatar`
    var avatarID: String
    var createdAt: Date
    /// Kleine, harmlose Fakten, die Lumi sich per `remember_fact` gemerkt hat (höchstens 4 Wörter je Fakt)
    var rememberedFacts: [String] = []

    init(
        id: UUID = UUID(),
        name: String,
        age: Int,
        favoriteTopics: [ChildTopic],
        avatar: ChildAvatar,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.age = age
        self.favoriteTopicIDs = favoriteTopics.map(\.rawValue)
        self.avatarID = avatar.rawValue
        self.createdAt = createdAt
    }

    var favoriteTopics: [ChildTopic] {
        favoriteTopicIDs.compactMap(ChildTopic.init(rawValue:))
    }

    var avatar: ChildAvatar {
        ChildAvatar(rawValue: avatarID) ?? .star
    }
}
