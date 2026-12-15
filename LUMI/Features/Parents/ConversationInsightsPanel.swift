import OSLog
import SwiftData
import SwiftUI

/// Elternbereich: Hinweise aus Gesprächen, heutige Gesprächszeit, letzte Geschichten, gehörte Nest-Geschichten und gemerkte Fakten.
struct ConversationInsightsPanel: View {
    let profiles: [ChildProfile]
    let dailyLimitMinutes: Int

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ParentAlertRecord.createdAt, order: .reverse) private var alerts: [ParentAlertRecord]
    @Query(sort: \ConversationLog.startedAt, order: .reverse) private var logs: [ConversationLog]
    @Query(sort: \StoryListenRecord.listenedAt, order: .reverse) private var storyListens: [StoryListenRecord]

    private static let logger = Logger(subsystem: "de.lumi.app", category: "ConversationInsights")
    private static let maxListedConversations = 5
    private static let maxListedStoryListens = 8

    private var store: LocalMemoryStore {
        LocalMemoryStore(context: modelContext)
    }

    var body: some View {
        VStack(spacing: 20) {
            if !alerts.isEmpty {
                alertsPanel
            }
            conversationsPanel
            storiesPanel
            factsPanel
        }
    }

    // MARK: - Hinweise

    private var alertsPanel: some View {
        LumiPanel(title: "Hinweise aus Gesprächen", systemImage: "exclamationmark.bubble.fill") {
            ForEach(alerts) { alert in
                VStack(alignment: .leading, spacing: 8) {
                    Label(alert.category.title, systemImage: alert.category.systemImage)
                        .font(LumiFont.nunito(17, weight: .heavy))
                        .foregroundStyle(alert.isAcknowledged ? LumiColor.textMutedStar : LumiColor.lumiAmber)
                    Text("\(childName(alert.childID)) · \(alert.createdAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(LumiFont.nunito(14, weight: .semibold))
                        .foregroundStyle(LumiColor.textMutedStar)
                    Text(alert.note)
                        .font(LumiFont.nunito(16, weight: .semibold))
                        .foregroundStyle(LumiColor.textWarmWhite)
                        .fixedSize(horizontal: false, vertical: true)
                    if !alert.isAcknowledged {
                        Button("Gesehen") {
                            acknowledge(alert)
                        }
                        .buttonStyle(LumiChipStyle(isSelected: true))
                        .frame(minHeight: LumiMetrics.minTouchTarget)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - Gesprächszeit & Verlauf

    private var conversationsPanel: some View {
        LumiPanel(title: "Gespräche", systemImage: "bubble.left.and.bubble.right.fill") {
            Text("Heute: \(minutesToday) von \(dailyLimitMinutes) Minuten")
                .font(LumiFont.nunito(17, weight: .heavy))
                .foregroundStyle(LumiColor.textWarmWhite)

            if logs.isEmpty {
                Text("Noch kein Gespräch mit Lumi.")
                    .font(LumiFont.nunito(16, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
            }

            ForEach(Array(logs.prefix(Self.maxListedConversations))) { log in
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(childName(log.childID)) · \(log.startedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(LumiFont.nunito(16, weight: .bold))
                        .foregroundStyle(LumiColor.textWarmWhite)
                    Text(detail(for: log))
                        .font(LumiFont.nunito(14, weight: .semibold))
                        .foregroundStyle(LumiColor.textMutedStar)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text("Gespeichert werden nur Dauer und Geschichtentitel – keine Tonaufnahmen und keine Mitschrift.")
                .font(LumiFont.nunito(14, weight: .semibold))
                .foregroundStyle(LumiColor.textMutedStar)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Nest-Geschichten

    private var storiesPanel: some View {
        LumiPanel(title: "Nest-Geschichten", systemImage: "book.fill") {
            if storyListens.isEmpty {
                Text("Noch keine Geschichte gehört.")
                    .font(LumiFont.nunito(16, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
            }

            ForEach(Array(storyListens.prefix(Self.maxListedStoryListens))) { listen in
                Button {
                    remove(listen)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(listen.storyTitle)
                                .foregroundStyle(LumiColor.textWarmWhite)
                                .multilineTextAlignment(.leading)
                            Text("\(childName(listen.childID)) · \(listen.listenedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(LumiFont.nunito(14, weight: .semibold))
                        }
                        Spacer()
                        Image(systemName: "xmark.circle.fill")
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(LumiChipStyle(isSelected: false))
                .accessibilityLabel("\(listen.storyTitle), \(childName(listen.childID)), entfernen")
            }

            if !storyListens.isEmpty {
                Button("Verlauf der Geschichten leeren") {
                    clearStoryListens()
                }
                .buttonStyle(LumiChipStyle(isSelected: true))
                .frame(minHeight: LumiMetrics.minTouchTarget)
            }

            Text("Die Geschichten laufen ohne Internet. Gespeichert werden nur Titel und Datum, wenn vorher im Nest ein Kind ausgewählt wurde.")
                .font(LumiFont.nunito(14, weight: .semibold))
                .foregroundStyle(LumiColor.textMutedStar)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Gemerkte Fakten

    private var factsPanel: some View {
        LumiPanel(title: "Lumi hat sich gemerkt", systemImage: "sparkles") {
            let profilesWithFacts = profiles.filter { !$0.rememberedFacts.isEmpty }
            if profilesWithFacts.isEmpty {
                Text("Noch nichts. Lumi merkt sich nur kleine, harmlose Dinge wie „Mag Igel“.")
                    .font(LumiFont.nunito(16, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(profilesWithFacts) { profile in
                VStack(alignment: .leading, spacing: 8) {
                    Text(profile.name)
                        .font(LumiFont.nunito(17, weight: .heavy))
                        .foregroundStyle(LumiColor.textWarmWhite)
                    ForEach(profile.rememberedFacts, id: \.self) { fact in
                        Button {
                            remove(fact, from: profile)
                        } label: {
                            HStack {
                                Text(fact)
                                Spacer()
                                Image(systemName: "xmark.circle.fill")
                            }
                        }
                        .buttonStyle(LumiChipStyle(isSelected: false))
                        .accessibilityLabel("\(fact) entfernen")
                    }
                }
            }
        }
    }

    // MARK: - Hilfen

    private var minutesToday: Int {
        let seconds = (try? store.usedConversationSeconds()) ?? 0
        return Int((seconds / 60).rounded(.up))
    }

    private func childName(_ id: UUID) -> String {
        profiles.first { $0.id == id }?.name ?? "Kind"
    }

    private func detail(for log: ConversationLog) -> String {
        let minutes = max(1, Int((log.durationSeconds / 60).rounded()))
        var parts = ["\(minutes) Min."]
        if let reason = log.endReason {
            parts.append(reason.title)
        }
        if !log.storyTitles.isEmpty {
            parts.append(log.storyTitles.joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }

    private func acknowledge(_ alert: ParentAlertRecord) {
        do {
            try store.acknowledge(alert)
        } catch {
            Self.logger.error("Hinweis nicht bestätigt: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func remove(_ listen: StoryListenRecord) {
        do {
            try store.removeStoryListen(listen)
        } catch {
            Self.logger.error("Geschichte nicht aus dem Verlauf entfernt: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func clearStoryListens() {
        do {
            try store.clearStoryListens()
        } catch {
            Self.logger.error("Geschichten-Verlauf nicht geleert: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func remove(_ fact: String, from profile: ChildProfile) {
        do {
            try store.removeFact(fact, from: profile)
        } catch {
            Self.logger.error("Fakt nicht entfernt: \(error.localizedDescription, privacy: .public)")
        }
    }
}
