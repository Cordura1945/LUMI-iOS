import Foundation
import OSLog
import SwiftData

/// Startoptionen für Simulator-Screenshots im CI. Wirken nur in DEBUG-Builds.
///
/// - `-LUMIInMemoryStore`: flüchtiger Speicher statt der echten Datenbank
/// - `-LUMISeedDemoProfiles`: drei Beispielkinder anlegen
/// - `-LUMIStartScreen nest|gate|parents|editor|conversation|stories|story`: direkt auf einem Screen starten
///   (`conversation` und `story` wählen das erste Kinderprofil aus; `story` öffnet die erste Nest-Geschichte)
/// - `-LUMIStoryDemo playing|finished`: Nest-Geschichte sofort abspielen bzw. gleich den Gute-Nacht-Zustand zeigen
/// - `-LUMIRealtimeDemo [greeting|riddle|alert|goodnight]`: Offline-Lumi statt echter Verbindung
/// - `-LUMISkipSleepScreen`: ohne „Lumi schläft“ direkt ins Intro (bei `-LUMIStartScreen` automatisch)
/// - `-LUMIAutoWake`: Lumi wird 1 s nach dem Start automatisch geweckt (Screenshots der Aufwach-Sequenz)
/// - `-LUMIWakeStep sleeping|glowing|blooming|revealing|awake`: eine Phase der Aufwach-Sequenz einfrieren
enum DebugLaunchOptions {
    private static let logger = Logger(subsystem: "de.lumi.app", category: "DebugLaunch")

    private static var arguments: [String] {
        #if DEBUG
        return ProcessInfo.processInfo.arguments
        #else
        return []
        #endif
    }

    static var usesInMemoryStore: Bool {
        arguments.contains("-LUMIInMemoryStore")
    }

    static var seedsDemoProfiles: Bool {
        arguments.contains("-LUMISeedDemoProfiles")
    }

    static var startPath: [AppCoordinator.Route] {
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMIStartScreen"),
            arguments.indices.contains(flagIndex + 1)
        else { return [] }

        switch arguments[flagIndex + 1] {
        case "nest": return [.nest]
        case "gate": return [.nest, .parentalGate]
        case "parents": return [.nest, .parentDashboard]
        case "editor": return [.nest, .parentDashboard, .profileEditor(profileID: nil)]
        case "conversation": return [.nest, .conversation]
        case "stories": return [.offlineStories]
        case "story":
            guard let firstStory = StoryCatalog.bundled.stories.first else { return [.offlineStories] }
            return [.offlineStories, .storyPlayer(storyID: firstStory.id)]
        default: return []
        }
    }

    static var skipsSleepScreen: Bool {
        arguments.contains("-LUMISkipSleepScreen") || !startPath.isEmpty
    }

    static var autoWake: Bool {
        arguments.contains("-LUMIAutoWake")
    }

    /// Eingefrorene Phase der Aufwach-Sequenz für Screenshots.
    static var frozenWakeStep: WakeStep? {
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMIWakeStep"),
            arguments.indices.contains(flagIndex + 1)
        else { return nil }
        return WakeStep(debugName: arguments[flagIndex + 1])
    }

    /// Offline-Demo des Live-Gesprächs, optional mit Szene.
    static var realtimeDemoScene: DemoRealtimeSession.Scene? {
        guard let flagIndex = arguments.firstIndex(of: "-LUMIRealtimeDemo") else { return nil }
        let sceneIndex = flagIndex + 1
        if arguments.indices.contains(sceneIndex), let scene = DemoRealtimeSession.Scene(rawValue: arguments[sceneIndex]) {
            return scene
        }
        return .greeting
    }

    enum StoryDemoState: String {
        case playing
        case finished
    }

    /// Zustand des Geschichten-Players für Screenshots.
    static var storyDemoState: StoryDemoState? {
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMIStoryDemo"),
            arguments.indices.contains(flagIndex + 1)
        else { return nil }
        return StoryDemoState(rawValue: arguments[flagIndex + 1])
    }

    /// Beim Direktstart ins Gespräch oder in eine Geschichte: erstes Kinderprofil als zuhörendes Kind.
    static func startChildID(_ context: ModelContext) -> UUID? {
        let needsChild = startPath.contains { route in
            switch route {
            case .conversation, .storyPlayer: true
            default: false
            }
        }
        guard needsChild else { return nil }
        do {
            return try LocalMemoryStore(context: context).profiles().first?.id
        } catch {
            logger.error("Startprofil nicht lesbar: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Legt Standard-Einstellungen und bei Bedarf Beispielkinder an.
    static func prepare(_ context: ModelContext) {
        let store = LocalMemoryStore(context: context)
        do {
            try store.settings()
            guard seedsDemoProfiles, try store.profileCount() == 0 else { return }
            let demoProfiles = [
                ChildProfileDraft(name: "Mia", age: 4, topics: [.stars, .forestAnimals], avatar: .hare),
                ChildProfileDraft(name: "Ben", age: 6, topics: [.diggers, .dinosaurs, .space], avatar: .tortoise),
                ChildProfileDraft(name: "Lotta", age: 3, topics: [.seaCreatures], avatar: .fish)
            ]
            for (offset, draft) in demoProfiles.enumerated() {
                try store.addProfile(from: draft, now: Date(timeIntervalSinceNow: Double(offset)))
            }
        } catch {
            logger.error("Startdaten konnten nicht vorbereitet werden: \(error.localizedDescription, privacy: .public)")
        }
    }
}
