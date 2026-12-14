import Foundation
import Observation
import OSLog

/// Woher Lumis Stimme kommt.
enum RealtimeMode: Equatable {
    /// Echtes Realtime-Modell über den eigenen Token-Server
    case live(TokenServiceConfiguration)
    /// Offline-Demo (Simulator, CI-Screenshots, Tests)
    case demo(DemoRealtimeSession.Scene)
    /// Weder Server eingerichtet noch Demo erlaubt (Release ohne Konfiguration)
    case unavailable

    /// Demo per Startoption hat Vorrang; ohne Token-Server läuft in DEBUG automatisch die Demo.
    static func resolve(bundle: Bundle = .main) -> RealtimeMode {
        if let scene = DebugLaunchOptions.realtimeDemoScene {
            return .demo(scene)
        }
        if let configuration = TokenServiceConfiguration.fromBundle(bundle) {
            return .live(configuration)
        }
        #if DEBUG
        return .demo(.greeting)
        #else
        return .unavailable
        #endif
    }
}

/// Schnellwünsche unter Lumi.
enum QuickWish: String, CaseIterable, Identifiable {
    case story
    case riddle
    case goodnight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .story: "Geschichte"
        case .riddle: "Rätsel"
        case .goodnight: "Gute Nacht"
        }
    }

    var systemImage: String {
        switch self {
        case .story: "book.fill"
        case .riddle: "puzzlepiece.fill"
        case .goodnight: "moon.zzz.fill"
        }
    }

    /// Was Lumi „hört“, wenn das Kind den Knopf drückt.
    var childMessage: String {
        switch self {
        case .story: "Erzähl mir bitte eine Geschichte!"
        case .riddle: "Ich möchte ein Rätsel raten!"
        case .goodnight: "Gute Nacht, Lumi!"
        }
    }
}

/// Steuert ein Live-Gespräch: Verbindung, Bildschirm-Signale, Zeitlimits und lokales Protokoll.
@MainActor
@Observable
final class ConversationModel {
    enum Phase: Equatable {
        case preparing
        case connecting
        case live
        case closing
        case ended(ConversationEndReason)
        case dailyLimitReached
        case microphoneDenied
        case noChildSelected
        case failed(String)

        var isActive: Bool {
            switch self {
            case .preparing, .connecting, .live, .closing: true
            case .ended, .dailyLimitReached, .microphoneDenied, .noChildSelected, .failed: false
            }
        }
    }

    enum Activity: Equatable {
        case listening
        case lumiSpeaking
        case childSpeaking
    }

    struct Riddle: Equatable {
        let question: String
        let hint: String?
        let choices: [String]
    }

    struct AlertNotice: Equatable {
        let category: ParentAlertCategory
    }

    private(set) var phase: Phase = .preparing
    private(set) var activity: Activity = .listening
    private(set) var lumiLine = ""
    private(set) var riddle: Riddle?
    private(set) var quickChoices: [String] = []
    private(set) var storyTitle: String?
    private(set) var alertNotice: AlertNotice?
    private(set) var childName = ""

    let timer: SessionTimerManager

    private let store: LocalMemoryStore
    private let video: LumiVideoEngine
    private let mode: RealtimeMode
    @ObservationIgnored private var session: LumiRealtimeSession?
    @ObservationIgnored private var log: ConversationLog?
    @ObservationIgnored private var child: ChildProfile?
    @ObservationIgnored private var childID: UUID?
    @ObservationIgnored private var farewellReason: SessionTimerPolicy.FarewellReason?
    @ObservationIgnored private var lastDurationSave: TimeInterval = 0
    @ObservationIgnored private var hasLeft = false

    private static let logger = Logger(subsystem: "de.lumi.app", category: "Conversation")
    private static let durationSaveInterval: TimeInterval = 15

    init(store: LocalMemoryStore, video: LumiVideoEngine, mode: RealtimeMode, timer: SessionTimerManager? = nil) {
        self.store = store
        self.video = video
        self.mode = mode
        self.timer = timer ?? SessionTimerManager()
    }

    // MARK: - Start

    func start(childID: UUID?) async {
        guard !hasLeft, !phase.isActive || phase == .preparing else { return }
        phase = .preparing
        self.childID = childID

        guard let childID, let child = loadChild(childID) else {
            phase = .noChildSelected
            return
        }
        self.child = child
        childName = child.name

        let settings: ParentSettings
        do {
            settings = try store.settings()
        } catch {
            Self.logger.error("Einstellungen nicht lesbar: \(error.localizedDescription, privacy: .public)")
            phase = .failed(RealtimeFailure.connectionLost.childMessage)
            return
        }

        let usedToday = (try? store.usedConversationSeconds()) ?? 0
        let remaining = SessionTimerPolicy.remainingDailySeconds(limitMinutes: settings.dailyLimitMinutes, usedSeconds: usedToday)
        guard SessionTimerPolicy.canStartConversation(remainingDailySeconds: remaining) else {
            phase = .dailyLimitReached
            return
        }

        let newSession: LumiRealtimeSession
        switch mode {
        case .unavailable:
            phase = .failed(RealtimeFailure.notConfigured.childMessage)
            return
        case .demo(let scene):
            newSession = DemoRealtimeSession(scene: scene)
        case .live(let configuration):
            let granted = await AudioSessionManager.requestMicrophoneAccess()
            guard !hasLeft else { return }
            guard granted else {
                phase = .microphoneDenied
                return
            }
            newSession = OpenAIRealtimeSession(
                tokenService: TokenService(configuration: configuration),
                profile: RealtimeSessionProfile(child: child, settings: settings)
            )
        }

        resetScreen()
        phase = .connecting
        video.switchLoop(to: .listening)

        newSession.onUpdate = { [weak self] update in
            self?.handle(update)
        }
        newSession.toolHandler = { [weak self] call in
            self?.perform(call) ?? "ok"
        }
        session = newSession

        do {
            log = try store.startConversation(childID: child.id)
        } catch {
            Self.logger.error("Gespräch konnte nicht protokolliert werden: \(error.localizedDescription, privacy: .public)")
        }
        lastDurationSave = 0
        timer.onAction = { [weak self] action in
            self?.handleTimer(action)
        }
        timer.onTick = { [weak self] elapsed in
            self?.saveDurationIfNeeded(elapsed: elapsed)
        }
        timer.start(policy: SessionTimerPolicy(remainingDailySeconds: remaining))

        do {
            try await newSession.start()
        } catch {
            guard !hasLeft, phase.isActive else { return }
            fail(error as? RealtimeFailure ?? .connectionLost)
        }
    }

    /// Nach einem Fehler erneut verbinden.
    func retry() async {
        guard !phase.isActive else { return }
        phase = .preparing
        await start(childID: childID)
    }

    // MARK: - Eingaben des Kindes

    func choose(_ text: String) {
        guard phase == .live || phase == .closing, let session else { return }
        timer.noteActivity()
        riddle = nil
        quickChoices = []
        activity = .listening
        session.sendChildText(text)
    }

    func quickWish(_ wish: QuickWish) {
        choose(wish.childMessage)
    }

    func hangUp() {
        end(.hungUp)
    }

    func acknowledgeAlert() {
        alertNotice = nil
        timer.noteActivity()
    }

    /// Screen wird verlassen (Zurück, Navigation).
    func leave() {
        hasLeft = true
        end(.hungUp)
    }

    func appWentToBackground() {
        end(.interrupted)
    }

    // MARK: - Meldungen der Verbindung

    private func handle(_ update: RealtimeUpdate) {
        guard phase.isActive else { return }

        switch update {
        case .connected:
            if phase == .connecting {
                phase = .live
            }
        case .lumiStartedSpeaking:
            activity = .lumiSpeaking
            video.switchLoop(to: .speaking)
        case .lumiFinishedSpeaking:
            activity = .listening
            if phase == .closing {
                end(closingEndReason)
            } else {
                video.switchLoop(to: .listening)
            }
        case .childStartedSpeaking:
            activity = .childSpeaking
            timer.noteActivity()
            video.switchLoop(to: .listening)
        case .childStoppedSpeaking:
            activity = .listening
            timer.noteActivity()
        case .lumiText(let text):
            lumiLine = text
        case .failed(let failure):
            fail(failure)
        }
    }

    /// Führt ein geprüftes Bildschirm-Signal aus. Die Rückgabe geht als Ergebnis an das Modell.
    private func perform(_ call: LumiToolCall) -> String {
        switch call {
        case .setMood(let mood):
            apply(mood)
            return "ok"

        case .showRiddle(let question, let hint, let choices):
            riddle = Riddle(question: question, hint: hint, choices: choices)
            quickChoices = []
            return "Rätselkarte wird angezeigt."

        case .setQuickChoices(let buttons):
            quickChoices = buttons
            return "Knöpfe werden angezeigt."

        case .setStoryTitle(let title):
            storyTitle = title
            if let log {
                do {
                    try store.addStoryTitle(title, to: log)
                } catch {
                    Self.logger.error("Geschichtentitel nicht gespeichert: \(error.localizedDescription, privacy: .public)")
                }
            }
            return "Titel wird angezeigt."

        case .rememberFact(let fact):
            guard let child else { return "nicht gespeichert" }
            do {
                return try store.rememberFact(fact, for: child) ? "gemerkt" : "nicht gespeichert"
            } catch {
                Self.logger.error("Fakt nicht gespeichert: \(error.localizedDescription, privacy: .public)")
                return "nicht gespeichert"
            }

        case .alertParents(let category, let note):
            alertNotice = AlertNotice(category: category)
            video.react(with: .comfort, thenLoop: currentLoop)
            if let child {
                do {
                    try store.addParentAlert(childID: child.id, category: category, note: note)
                } catch {
                    Self.logger.error("Eltern-Hinweis nicht gespeichert: \(error.localizedDescription, privacy: .public)")
                }
            }
            return "Der Hinweis für die Eltern wird angezeigt. Bleib ruhig und liebevoll."

        case .triggerGoodnight:
            beginClosing()
            video.react(with: .fallAsleep, thenLoop: .idleLoop)
            return "Die Verabschiedung läuft. Sag nur noch leise Gute Nacht."
        }
    }

    private var currentLoop: LumiClip {
        activity == .lumiSpeaking ? .speaking : .listening
    }

    private func apply(_ mood: LumiMood) {
        switch mood {
        case .hello: video.react(with: .helloWave, thenLoop: currentLoop)
        case .listening: video.switchLoop(to: .listening)
        case .speaking: video.switchLoop(to: .speaking)
        case .thinking: video.react(with: .thinking, thenLoop: currentLoop)
        case .happy: video.react(with: .happy, thenLoop: currentLoop)
        case .comfort: video.react(with: .comfort, thenLoop: currentLoop)
        case .sleepy: video.react(with: .fallAsleep, thenLoop: .idleLoop)
        }
    }

    // MARK: - Zeitlimits

    private func handleTimer(_ action: SessionTimerPolicy.Action) {
        switch action {
        case .none:
            return
        case .beginFarewell(let reason):
            farewellReason = reason
            beginClosing()
            switch reason {
            case .timeLimit:
                session?.sendSystemNote("Die Gesprächszeit ist fast vorbei. Verabschiede dich jetzt liebevoll in höchstens zwei kurzen Sätzen und rufe trigger_goodnight auf.")
            case .silence:
                session?.sendSystemNote("Das Kind hat lange nichts gesagt. Verabschiede dich leise und liebevoll in einem kurzen Satz und rufe trigger_goodnight auf.")
            }
        case .endNow(let reason):
            end(reason == .goodnight ? closingEndReason : reason)
        }
    }

    private var closingEndReason: ConversationEndReason {
        switch farewellReason {
        case .timeLimit: .timeLimit
        case .silence: .silence
        case nil: .goodnight
        }
    }

    private func beginClosing() {
        guard phase == .live || phase == .connecting else { return }
        phase = .closing
        riddle = nil
        quickChoices = []
        timer.beginClosing()
    }

    private func saveDurationIfNeeded(elapsed: TimeInterval) {
        guard let log, elapsed - lastDurationSave >= Self.durationSaveInterval else { return }
        lastDurationSave = elapsed
        do {
            try store.updateDuration(of: log)
        } catch {
            Self.logger.error("Dauer nicht gespeichert: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Ende

    private func end(_ reason: ConversationEndReason) {
        guard phase.isActive else { return }
        timer.stop()
        timer.onAction = nil
        timer.onTick = nil
        session?.stop()
        session = nil
        if let log {
            do {
                try store.finishConversation(log, reason: reason)
            } catch {
                Self.logger.error("Gesprächsende nicht gespeichert: \(error.localizedDescription, privacy: .public)")
            }
        }
        log = nil
        activity = .listening
        riddle = nil
        quickChoices = []
        phase = .ended(reason)
        video.switchLoop(to: .idleLoop)
    }

    private func fail(_ failure: RealtimeFailure) {
        guard phase.isActive else { return }
        end(.connectionFailed)
        phase = .failed(failure.childMessage)
    }

    private func resetScreen() {
        activity = .listening
        lumiLine = ""
        riddle = nil
        quickChoices = []
        storyTitle = nil
        alertNotice = nil
        farewellReason = nil
    }

    private func loadChild(_ id: UUID) -> ChildProfile? {
        do {
            return try store.profile(id: id)
        } catch {
            Self.logger.error("Kinderprofil nicht lesbar: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
