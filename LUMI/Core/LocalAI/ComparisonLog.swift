import Foundation
import Observation

/// Wer eine Antwort formuliert hat.
enum AnswerSource: String, Equatable, Sendable {
    case prepared = "Vorbereitet"
    case localModel = "Lokales Modell"
    /// Das Modell hatte nichts Brauchbares; Lumi hat den geprüften Satz gesagt.
    case fallback = "Ersatzsatz"
    case online = "Online"
}

/// Antwortzeiten der letzten Gespräche für den Vergleich. Bleibt nur im Arbeitsspeicher
/// und enthält bewusst nicht, was gesagt wurde.
@MainActor
@Observable
final class ComparisonLog {
    struct Entry: Identifiable, Equatable {
        let id = UUID()
        let mode: String
        let source: AnswerSource
        let seconds: Double
    }

    struct Summary: Identifiable, Equatable {
        let mode: String
        let count: Int
        let median: Double
        let fallbacks: Int
        var id: String { mode }
    }

    static let shared = ComparisonLog()
    static let maxEntries = 120

    private(set) var entries: [Entry] = []

    func add(mode: String, source: AnswerSource, seconds: Double) {
        entries.append(Entry(mode: mode, source: source, seconds: seconds))
        if entries.count > Self.maxEntries {
            entries.removeFirst(entries.count - Self.maxEntries)
        }
    }

    func clear() { entries.removeAll() }

    var summaries: [Summary] {
        Dictionary(grouping: entries, by: \.mode).map { mode, items in
            let sorted = items.map(\.seconds).sorted()
            return Summary(mode: mode, count: items.count, median: sorted[sorted.count / 2], fallbacks: items.filter { $0.source == .fallback }.count)
        }
        .sorted { $0.mode < $1.mode }
    }
}

/// Die festen Vergleichssätze aus Hans' Auftrag.
enum ComparisonPhrases {
    static let all = [
        "Flieg in den Flüsterwald",
        "Ich mag den dunklen Wald nicht",
        "Warum sieht der Mond aus wie eine Banane?",
        "Erzähl eine Geschichte",
        "Gute Nacht"
    ]
}

/// Lässt die Vergleichssätze still (ohne Ton, ohne Mikrofon, ohne App-Aktion) durch beide Offline-Wege laufen.
@MainActor
@Observable
final class OfflineTrial {
    struct Row: Identifiable, Equatable {
        let id = UUID()
        let phrase: String
        let prepared: String
        let action: String?
        var model: String?
        var firstSentenceSeconds: Double?
        var tokensPerSecond: Double?
    }

    private(set) var rows: [Row] = []
    private(set) var isRunning = false
    private(set) var loadSeconds: Double?
    private(set) var memoryMegabytes: Int?
    private(set) var problem: String?
    private(set) var modelTitle: String?

    @ObservationIgnored private var task: Task<Void, Never>?

    func start(modelID: LocalModelID?, library: LocalModelLibrary = .shared, runtime: LocalTextGenerating = LocalModelRuntime.shared) {
        cancel()
        rows = []
        problem = nil
        loadSeconds = nil
        memoryMegabytes = nil
        isRunning = true
        modelTitle = modelID?.spec.title
        task = Task { [weak self] in
            await self?.run(modelID: modelID, library: library, runtime: runtime)
            guard !Task.isCancelled else { return }
            self?.isRunning = false
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        isRunning = false
    }

    private func run(modelID: LocalModelID?, library: LocalModelLibrary, runtime: LocalTextGenerating) async {
        var answerer: LocalAnswerer?
        if let modelID, let url = library.readyURL(modelID) {
            do {
                let started = ContinuousClock.now
                try await runtime.load(modelID.spec, from: url)
                guard !Task.isCancelled else { return }
                loadSeconds = started.duration(to: .now).lumiSeconds
                answerer = LocalAnswerer(runtime: runtime, spec: modelID.spec, prompt: try LocalPrompt.load(), age: 4)
            } catch {
                problem = "Das Modell konnte nicht geladen werden. Vermutlich ist zu wenig Arbeitsspeicher frei."
            }
        }

        for phrase in ComparisonPhrases.all {
            guard !Task.isCancelled else { return }
            let reply = LocalLumiDialogue.reply(to: phrase)
            var row = Row(phrase: phrase, prepared: reply.text, action: Self.actionText(reply.tools))
            if reply.isOpen, let answerer {
                let started = ContinuousClock.now
                var sentences: [String] = []
                do {
                    for try await event in answerer.answer(to: phrase, knowledge: reply.knowledge, place: .baumhaus, history: []) {
                        switch event {
                        case .sentence(let sentence):
                            if sentences.isEmpty { row.firstSentenceSeconds = started.duration(to: .now).lumiSeconds }
                            sentences.append(sentence)
                        case .finished(let stats):
                            row.tokensPerSecond = stats?.tokensPerSecond
                        }
                    }
                } catch {
                    problem = "Das Modell hat bei einem Satz abgebrochen."
                }
                row.model = sentences.isEmpty ? "(kein brauchbarer Satz, Lumi nimmt den vorbereiteten)" : sentences.joined(separator: " ")
            }
            guard !Task.isCancelled else { return }
            rows.append(row)
        }
        memoryMegabytes = MemoryFootprint.currentBytes().map { Int($0 / 1_000_000) }
    }

    private static func actionText(_ tools: [LumiToolCall]) -> String? {
        for tool in tools {
            switch tool {
            case .travel(let place): return "Flug \(place.destinationPhrase)"
            case .playNestStory: return "Nest-Geschichte startet"
            case .triggerGoodnight: return "Lumi schläft ein"
            case .move(.licht_an): return "Laterne an"
            default: continue
            }
        }
        return nil
    }

    /// Text zum Weitergeben. Enthält nur die festen Testsätze.
    var report: String {
        var lines = ["Lumi Offline-Testlauf, Modell: \(modelTitle ?? "keins")"]
        if let loadSeconds { lines.append(String(format: "Laden: %.1f s", loadSeconds)) }
        if let memoryMegabytes { lines.append("Speicher der App: \(memoryMegabytes) MB") }
        for row in rows {
            lines.append("")
            lines.append("„\(row.phrase)“")
            if let action = row.action { lines.append("App-Aktion: \(action)") }
            lines.append("Vorbereitet: \(row.prepared)")
            if let model = row.model {
                let time = row.firstSentenceSeconds.map { String(format: " [%.1f s bis zum ersten Satz, %.0f Token/s]", $0, row.tokensPerSecond ?? 0) } ?? ""
                lines.append("Modell: \(model)\(time)")
            }
        }
        for summary in ComparisonLog.shared.summaries {
            lines.append("")
            lines.append(String(format: "Gespräch %@: %d Antworten, Mitte %.1f s", summary.mode, summary.count, summary.median))
        }
        return lines.joined(separator: "\n")
    }
}
