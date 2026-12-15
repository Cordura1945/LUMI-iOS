import Foundation
import OSLog
import SwiftData

/// Startoptionen für Simulator-Screenshots im CI. Wirken nur in DEBUG-Builds.
///
/// - `-LUMIInMemoryStore`: flüchtiger Speicher statt der echten Datenbank
/// - `-LUMISeedDemoProfiles`: drei Beispielkinder anlegen
/// - `-LUMIStartScreen nest|gate|parents|editor|conversation`: direkt auf einem Screen starten
///   (`conversation` wählt das erste Kinderprofil aus)
/// - `-LUMIRealtimeDemo [greeting|riddle|alert|goodnight]`: Offline-Lumi statt echter Verbindung
/// - `-LUMISkipSleepScreen`: ohne „Lumi schläft“ direkt ins Intro (bei `-LUMIStartScreen` automatisch)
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
        default: return []
        }
    }

    static var skipsSleepScreen: Bool {
        arguments.contains("-LUMISkipSleepScreen") || !startPath.isEmpty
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

    /// Beim Direktstart ins Gespräch: erstes Kinderprofil als zuhörendes Kind.
    static func startChildID(_ context: ModelContext) -> UUID? {
        guard startPath.contains(.conversation) else { return nil }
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
