import Foundation
import SwiftData

/// Einziger Zugang für Änderungen am lokalen Gedächtnis.
/// Prüft alle Eingaben, bevor sie gespeichert werden. Nichts verlässt das Gerät.
struct LocalMemoryStore {
    static let maxProfiles = 6

    let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    // MARK: - Kinderprofile

    func profiles() throws -> [ChildProfile] {
        try context.fetch(FetchDescriptor<ChildProfile>(sortBy: [SortDescriptor(\.createdAt)]))
    }

    func profile(id: UUID) throws -> ChildProfile? {
        let targetID = id
        var descriptor = FetchDescriptor<ChildProfile>(predicate: #Predicate { $0.id == targetID })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func profileCount() throws -> Int {
        try context.fetchCount(FetchDescriptor<ChildProfile>())
    }

    @discardableResult
    func addProfile(from draft: ChildProfileDraft, now: Date = .now) throws -> ChildProfile {
        if let error = draft.validationErrors.first {
            throw error
        }
        guard try profileCount() < Self.maxProfiles else {
            throw ProfileValidationError.profileLimitReached
        }
        let profile = ChildProfile(
            name: draft.normalizedName,
            age: draft.age,
            favoriteTopics: draft.topics,
            avatar: draft.avatar,
            createdAt: now
        )
        context.insert(profile)
        try context.save()
        return profile
    }

    func update(_ profile: ChildProfile, from draft: ChildProfileDraft) throws {
        if let error = draft.validationErrors.first {
            throw error
        }
        profile.name = draft.normalizedName
        profile.age = draft.age
        profile.favoriteTopicIDs = draft.topics.map(\.rawValue)
        profile.avatarID = draft.avatar.rawValue
        try context.save()
    }

    func delete(_ profile: ChildProfile) throws {
        context.delete(profile)
        try context.save()
    }

    // MARK: - Eltern-Einstellungen

    /// Liefert die Einstellungen und legt sie beim ersten Aufruf mit Standardwerten an.
    @discardableResult
    func settings() throws -> ParentSettings {
        var descriptor = FetchDescriptor<ParentSettings>(sortBy: [SortDescriptor(\.updatedAt)])
        descriptor.fetchLimit = 1
        if let existing = try context.fetch(descriptor).first {
            return existing
        }
        let settings = ParentSettings()
        context.insert(settings)
        try context.save()
        return settings
    }

    /// Speichert geänderte Einstellungen und hält alle Werte in ihren erlaubten Bereichen.
    func saveSettings(_ settings: ParentSettings, now: Date = .now) throws {
        settings.speechRate = ParentSettingsLimits.clamp(settings.speechRate, to: ParentSettingsLimits.speechRate)
        settings.listeningPatienceSeconds = ParentSettingsLimits.clamp(settings.listeningPatienceSeconds, to: ParentSettingsLimits.listeningPatience)
        settings.dailyLimitMinutes = ParentSettingsLimits.clamp(settings.dailyLimitMinutes, to: ParentSettingsLimits.dailyLimitMinutes)
        if LumiVoice(rawValue: settings.voiceID) == nil {
            settings.voiceID = ParentSettingsLimits.defaultVoice.rawValue
        }
        settings.updatedAt = now
        try context.save()
    }

    // MARK: - Alles löschen

    /// Löscht sofort und unwiderruflich alle Profile und Einstellungen und legt frische Standard-Einstellungen an.
    func deleteAllData() throws {
        for profile in try context.fetch(FetchDescriptor<ChildProfile>()) {
            context.delete(profile)
        }
        for settings in try context.fetch(FetchDescriptor<ParentSettings>()) {
            context.delete(settings)
        }
        try context.save()
        try settings()
    }
}
