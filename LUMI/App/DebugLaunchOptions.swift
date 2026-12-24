import Foundation
import OSLog
import SwiftData

/// Startoptionen für Simulator-Screenshots im CI. Wirken nur in DEBUG-Builds.
///
/// - `-LUMIInMemoryStore`: flüchtiger Speicher statt der echten Datenbank
/// - `-LUMISeedDemoProfiles`: drei Beispielkinder anlegen
/// - `-LUMIStartScreen gate|parents|editor`: direkt im Elternbereich starten
/// - `-LUMIRealtimeDemo [greeting|riddle|story|alert|goodnight]`: Offline-Lumi statt echter Verbindung
/// - `-LUMISkipOpening`: ohne Startfilm, Lumi schläft beim Start
/// - `-LUMISkipSleepScreen`: ohne „Lumi schläft“ direkt wach starten
/// - `-LUMISkipIntro`: wach ohne Schlaf-Screen und ohne Lumis Vorstellung, das Gespräch beginnt sofort
/// - `-LUMIAutoWake`: Lumi wird 1 s nach dem Start automatisch geweckt (Screenshots der Aufwach-Sequenz)
/// - `-LUMIWakeStep sleeping|glowing|blooming|revealing|awake`: eine Phase der Aufwach-Sequenz einfrieren
/// - `-LUMITalkMode prepared|local_model|online`: Gesprächsart für diesen Start
/// - `-LUMITapInput`: offline ohne Mikrofon, das Kind tippt
/// - `-LUMIDaytime 1|0`: Baumhaus nach dem Aufwachen bei Tag (1) oder Nacht (0), unabhängig von der Uhrzeit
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
        case "gate": return [.parentalGate]
        case "parents": return [.parentDashboard]
        case "editor": return [.parentDashboard, .profileEditor(profileID: nil)]
        default: return []
        }
    }

    static var talkMode: TalkMode? {
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMITalkMode"),
            arguments.indices.contains(flagIndex + 1)
        else { return nil }
        return TalkMode(rawValue: arguments[flagIndex + 1])
    }

    static var usesTapInput: Bool {
        arguments.contains("-LUMITapInput")
    }

    /// Startfilm: immer, außer die Startoptionen zeigen etwas anderes.
    static var playsOpening: Bool {
        !arguments.contains("-LUMISkipOpening") && !skipsSleepScreen && !autoWake && frozenWakeStep == nil && startPath.isEmpty
            && realtimeDemoScene == nil && tourInterval == nil && forcedPlace == nil && !isRunningTests
    }

    /// Startfilm mit Vorstellung (1) oder Begrüßung (0): `-LUMIIntroduction 1|0`.
    static var forcedIntroduction: Bool? {
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMIIntroduction"),
            arguments.indices.contains(flagIndex + 1)
        else { return nil }
        return arguments[flagIndex + 1] == "1"
    }

    private static var isRunningTests: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        return false
        #endif
    }

    static var skipsSleepScreen: Bool {
        arguments.contains("-LUMISkipSleepScreen") || skipsIntro
    }

    static var skipsIntro: Bool {
        arguments.contains("-LUMISkipIntro")
    }

    static var autoWake: Bool {
        arguments.contains("-LUMIAutoWake")
    }

    /// Tag oder Nacht im Baumhaus für Screenshots (`nil`: nach der Uhrzeit).
    static var forcedDaytime: Bool? {
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMIDaytime"),
            arguments.indices.contains(flagIndex + 1)
        else { return nil }
        return arguments[flagIndex + 1] == "1"
    }

    /// Ein anderer Tag für Jahreszeiten und Feste: `-LUMIDate 2026-04-05`.
    static var forcedDate: Date? {
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMIDate"),
            arguments.indices.contains(flagIndex + 1)
        else { return nil }
        let parts = arguments[flagIndex + 1].split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    /// Ein Spiel direkt öffnen, in seiner Welt: `-LUMIGame regenbogen`.
    static var forcedGame: LumiGame? {
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMIGame"),
            arguments.indices.contains(flagIndex + 1)
        else { return nil }
        return LumiGame(rawValue: arguments[flagIndex + 1])
    }

    /// Spielwelt beim Start für Screenshots: `-LUMIPlace wolkenland|fluesterwald|maerchendorf|geheimes_baumhaus`.
    static var forcedPlace: LumiPlace? {
        if let game = forcedGame { return game.place }
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMIPlace"),
            arguments.indices.contains(flagIndex + 1)
        else { return nil }
        return LumiPlace(rawValue: arguments[flagIndex + 1])
    }

    /// Rundflug durch alle Welten für Dauerläufe und Aufnahmen: `-LUMITour <Sekunden zwischen den Flügen>`.
    static var tourInterval: TimeInterval? {
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMITour"),
            arguments.indices.contains(flagIndex + 1),
            let seconds = TimeInterval(arguments[flagIndex + 1]),
            seconds >= 1
        else { return nil }
        return seconds
    }

    /// Wetter im Baumhaus-Fenster für Screenshots: `-LUMIWeather clear|rain|leaves|snow`.
    static var forcedWeather: TreeHouseWeather? {
        guard
            let flagIndex = arguments.firstIndex(of: "-LUMIWeather"),
            arguments.indices.contains(flagIndex + 1)
        else { return nil }
        switch arguments[flagIndex + 1] {
        case "rain": return .rain
        case "leaves": return .leaves
        case "snow": return .snow
        default: return .clear
        }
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
