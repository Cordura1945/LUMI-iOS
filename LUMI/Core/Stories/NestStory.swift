import AVFoundation
import Foundation
import OSLog

/// Eine fest eingebaute Gute-Nacht-Geschichte. Text und Audio liegen im App-Bundle,
/// die Geschichte funktioniert deshalb komplett ohne Internet.
struct NestStory: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    /// Ein Satz für Eltern (Kinder sehen vor allem Bild und Titel)
    let teaser: String
    /// SF-Symbol der Titelkarte
    let systemImage: String
    let paragraphs: [String]

    /// Ruhiges Gute-Nacht-Tempo der Schätzung (Wörter pro Minute)
    static let estimatedWordsPerMinute = 115.0
    /// Pause zwischen zwei Absätzen in Sekunden
    static let paragraphPauseSeconds = 1.1

    /// Dateiname der Audiodatei im Bundle (ohne Endung), z. B. `story_fips`.
    var audioFileName: String {
        "story_\(id)"
    }

    func audioURL(in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: audioFileName, withExtension: "m4a")
    }

    var wordCount: Int {
        paragraphs.reduce(0) { $0 + $1.split(whereSeparator: \.isWhitespace).count }
    }

    /// Geschätzte Dauer, falls keine Audiodatei vorhanden ist (Systemstimme).
    var estimatedDuration: TimeInterval {
        Double(wordCount) / Self.estimatedWordsPerMinute * 60 + Double(max(0, paragraphs.count - 1)) * Self.paragraphPauseSeconds
    }

    /// Ganze Minuten für die Anzeige, mindestens 1.
    static func displayMinutes(for duration: TimeInterval) -> Int {
        max(1, Int((duration / 60).rounded()))
    }
}

enum StoryCatalogError: Error, Equatable {
    case missingFile
    case unreadable(String)
}

/// Lädt die Geschichten aus `stories.json` im App-Bundle.
struct StoryCatalog: Sendable {
    let stories: [NestStory]

    private static let logger = Logger(subsystem: "de.lumi.app", category: "StoryCatalog")
    static let fileName = "stories"

    private struct File: Decodable {
        let version: Int
        let stories: [NestStory]
    }

    init(stories: [NestStory]) {
        self.stories = stories
    }

    static func load(from bundle: Bundle) throws -> StoryCatalog {
        guard let url = bundle.url(forResource: fileName, withExtension: "json") else {
            throw StoryCatalogError.missingFile
        }
        do {
            let data = try Data(contentsOf: url)
            return try decode(data)
        } catch let error as StoryCatalogError {
            throw error
        } catch {
            throw StoryCatalogError.unreadable(error.localizedDescription)
        }
    }

    static func decode(_ data: Data) throws -> StoryCatalog {
        do {
            let file = try JSONDecoder().decode(File.self, from: data)
            let valid = file.stories.filter { !$0.id.isEmpty && !$0.title.isEmpty && !$0.paragraphs.isEmpty }
            return StoryCatalog(stories: valid)
        } catch {
            throw StoryCatalogError.unreadable(error.localizedDescription)
        }
    }

    /// Die eingebauten Geschichten. Fehlt die Datei, bleibt die Liste leer (und es wird protokolliert).
    static let bundled: StoryCatalog = {
        do {
            return try load(from: Bundle(for: StoryBundleToken.self))
        } catch {
            logger.error("Geschichten nicht lesbar: \(String(describing: error), privacy: .public)")
            return StoryCatalog(stories: [])
        }
    }()

    func story(id: String) -> NestStory? {
        stories.first { $0.id == id }
    }
}

/// Anker, um das App-Bundle auch aus Tests sicher zu finden.
final class StoryBundleToken {}

/// Merkt sich die echte Länge der Audiodateien, damit die Liste nicht bei jedem Zeichnen Dateien öffnet.
@MainActor
enum StoryDurationCache {
    private static var durations: [String: TimeInterval] = [:]

    static func duration(of story: NestStory, in bundle: Bundle = Bundle(for: StoryBundleToken.self)) -> TimeInterval {
        if let cached = durations[story.id] {
            return cached
        }
        var duration = story.estimatedDuration
        if let url = story.audioURL(in: bundle), let player = try? AVAudioPlayer(contentsOf: url), player.duration > 0 {
            duration = player.duration
        }
        durations[story.id] = duration
        return duration
    }
}
