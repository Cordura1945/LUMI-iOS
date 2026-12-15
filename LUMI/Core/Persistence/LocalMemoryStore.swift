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

    /// Löscht ein Profil samt seinen Gesprächen, Eltern-Hinweisen und gehörten Geschichten.
    func delete(_ profile: ChildProfile) throws {
        let childID = profile.id
        for log in try context.fetch(FetchDescriptor<ConversationLog>(predicate: #Predicate { $0.childID == childID })) {
            context.delete(log)
        }
        for alert in try context.fetch(FetchDescriptor<ParentAlertRecord>(predicate: #Predicate { $0.childID == childID })) {
            context.delete(alert)
        }
        for listen in try context.fetch(FetchDescriptor<StoryListenRecord>(predicate: #Predicate { $0.childID == childID })) {
            context.delete(listen)
        }
        context.delete(profile)
        try context.save()
    }

    // MARK: - Gemerkte Fakten

    static let maxRememberedFacts = 12

    /// Speichert einen geprüften, harmlosen Fakt. Doppelte werden ignoriert, die ältesten fallen bei Überlauf weg.
    @discardableResult
    func rememberFact(_ fact: String, for profile: ChildProfile) throws -> Bool {
        let cleaned = fact.trimmingCharacters(in: .whitespacesAndNewlines)
        guard LumiToolParser.isHarmlessFact(cleaned) else { return false }
        guard !profile.rememberedFacts.contains(where: { $0.caseInsensitiveCompare(cleaned) == .orderedSame }) else {
            return true
        }
        var facts = profile.rememberedFacts
        facts.append(cleaned)
        if facts.count > Self.maxRememberedFacts {
            facts.removeFirst(facts.count - Self.maxRememberedFacts)
        }
        profile.rememberedFacts = facts
        try context.save()
        return true
    }

    func removeFact(_ fact: String, from profile: ChildProfile) throws {
        profile.rememberedFacts.removeAll { $0 == fact }
        try context.save()
    }

    // MARK: - Gespräche

    static let maxStoryTitlesPerConversation = 20

    func startConversation(childID: UUID, now: Date = .now) throws -> ConversationLog {
        let log = ConversationLog(childID: childID, startedAt: now)
        context.insert(log)
        try context.save()
        return log
    }

    /// Hält die Dauer laufend aktuell, damit das Tageslimit auch nach einem Absturz stimmt.
    func updateDuration(of log: ConversationLog, now: Date = .now) throws {
        log.durationSeconds = max(0, now.timeIntervalSince(log.startedAt))
        try context.save()
    }

    func finishConversation(_ log: ConversationLog, reason: ConversationEndReason, now: Date = .now) throws {
        guard log.endedAt == nil else { return }
        log.endedAt = now
        log.durationSeconds = max(0, now.timeIntervalSince(log.startedAt))
        log.endReasonID = reason.rawValue
        try context.save()
    }

    func addStoryTitle(_ title: String, to log: ConversationLog) throws {
        guard !log.storyTitles.contains(title), log.storyTitles.count < Self.maxStoryTitlesPerConversation else { return }
        log.storyTitles.append(title)
        try context.save()
    }

    func conversations() throws -> [ConversationLog] {
        try context.fetch(FetchDescriptor<ConversationLog>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)]))
    }

    /// Gesprächszeit aller Kinder an dem Kalendertag von `day` (Tageslimit gilt pro Gerät).
    func usedConversationSeconds(on day: Date = .now, calendar: Calendar = .current) throws -> TimeInterval {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return 0 }
        let descriptor = FetchDescriptor<ConversationLog>(predicate: #Predicate { log in
            log.startedAt >= start && log.startedAt < end
        })
        return try context.fetch(descriptor).reduce(0) { $0 + $1.durationSeconds }
    }

    // MARK: - Eltern-Hinweise

    @discardableResult
    func addParentAlert(childID: UUID, category: ParentAlertCategory, note: String, now: Date = .now) throws -> ParentAlertRecord {
        let alert = ParentAlertRecord(childID: childID, category: category, note: note, createdAt: now)
        context.insert(alert)
        try context.save()
        return alert
    }

    func parentAlerts() throws -> [ParentAlertRecord] {
        try context.fetch(FetchDescriptor<ParentAlertRecord>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))
    }

    func acknowledge(_ alert: ParentAlertRecord) throws {
        alert.isAcknowledged = true
        try context.save()
    }

    // MARK: - Nest-Geschichten

    static let maxStoryListensPerChild = 30

    /// Merkt sich, dass ein Kind eine Nest-Geschichte gestartet hat. Die ältesten Einträge fallen bei Überlauf weg.
    @discardableResult
    func recordStoryListen(_ story: NestStory, childID: UUID, now: Date = .now) throws -> StoryListenRecord {
        let record = StoryListenRecord(childID: childID, storyID: story.id, storyTitle: story.title, listenedAt: now)
        context.insert(record)
        try context.save()
        let existing = try storyListens(childID: childID)
        if existing.count > Self.maxStoryListensPerChild {
            for old in existing.dropFirst(Self.maxStoryListensPerChild) {
                context.delete(old)
            }
            try context.save()
        }
        return record
    }

    /// Gehörte Geschichten, neueste zuerst; ohne `childID` für alle Kinder.
    func storyListens(childID: UUID? = nil) throws -> [StoryListenRecord] {
        let sort = [SortDescriptor(\StoryListenRecord.listenedAt, order: .reverse)]
        if let childID {
            let targetID = childID
            return try context.fetch(FetchDescriptor<StoryListenRecord>(predicate: #Predicate { $0.childID == targetID }, sortBy: sort))
        }
        return try context.fetch(FetchDescriptor<StoryListenRecord>(sortBy: sort))
    }

    func removeStoryListen(_ record: StoryListenRecord) throws {
        context.delete(record)
        try context.save()
    }

    func clearStoryListens() throws {
        for record in try context.fetch(FetchDescriptor<StoryListenRecord>()) {
            context.delete(record)
        }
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

    /// Löscht sofort und unwiderruflich alle Profile, Gespräche, Eltern-Hinweise, gehörten Geschichten und Einstellungen und legt frische Standard-Einstellungen an.
    func deleteAllData() throws {
        for profile in try context.fetch(FetchDescriptor<ChildProfile>()) {
            context.delete(profile)
        }
        for settings in try context.fetch(FetchDescriptor<ParentSettings>()) {
            context.delete(settings)
        }
        for log in try context.fetch(FetchDescriptor<ConversationLog>()) {
            context.delete(log)
        }
        for alert in try context.fetch(FetchDescriptor<ParentAlertRecord>()) {
            context.delete(alert)
        }
        for listen in try context.fetch(FetchDescriptor<StoryListenRecord>()) {
            context.delete(listen)
        }
        try context.save()
        try settings()
    }
}
