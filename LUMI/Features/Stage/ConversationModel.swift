import Foundation
import Observation
import OSLog

/// Woher Lumis Stimme kommt.
enum RealtimeMode: Equatable {
    /// Echtes Realtime-Modell über den eigenen Token-Server
    case live(TokenServiceConfiguration)
    /// Offline-Demo (Simulator, CI-Screenshots, Tests)
    case demo(DemoRealtimeSession.Scene)
    /// Auf dem Gerät mit fest vorbereiteten Antworten
    case prepared(LocalInput)
    /// Auf dem Gerät mit lokalem Sprachmodell
    case localModel(LocalModelID, LocalInput)
    /// Weder Server eingerichtet noch Demo erlaubt (Release ohne Konfiguration)
    case unavailable

    /// Demo per Startoption hat Vorrang. Sonst gilt genau die im Elternbereich gewählte Gesprächsart.
    /// Online gibt es nur nach bewusster Wahl; ein Offline-Modus wird nie durch Online ersetzt.
    @MainActor
    static func resolve(bundle: Bundle = .main, store: TalkModeStore = .shared) -> RealtimeMode {
        if let scene = DebugLaunchOptions.realtimeDemoScene {
            return .demo(scene)
        }
        let input: LocalInput = DebugLaunchOptions.usesTapInput ? .tap : .voice
        switch store.mode {
        case .prepared:
            return .prepared(input)
        case .localModel:
            return .localModel(store.modelID, input)
        case .online:
            return TokenServiceConfiguration.fromBundle(bundle).map(RealtimeMode.live) ?? .unavailable
        }
    }

    /// Anzeige auf der Bühne: Wer spricht gerade, und bleibt alles auf dem Gerät?
    var badge: String {
        switch self {
        case .live, .unavailable: "Online"
        case .demo: "Demo"
        case .prepared(.voice): "Offline"
        case .prepared(.tap): "Offline · Tippen"
        case .localModel(let id, .voice): "Experiment · \(id.spec.title)"
        case .localModel(let id, .tap): "Experiment · \(id.spec.title) · Tippen"
        }
    }

    var isOnline: Bool {
        switch self {
        case .live, .unavailable: true
        case .demo, .prepared, .localModel: false
        }
    }

    var usesTapInput: Bool {
        switch self {
        case .prepared(.tap), .localModel(_, .tap): true
        default: false
        }
    }
}

/// Steuert ein Live-Gespräch: Verbindung, Lumis Animation, Zeitlimits und lokales Protokoll.
/// Das Kind spricht nur; es gibt keine Knöpfe. Wünscht es sich eine Nest-Geschichte, endet das Gespräch
/// mit `.ended(.story)` und `requestedStory` sagt, welche Geschichte jetzt läuft.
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
        case lumiThinking
    }

    struct AlertNotice: Equatable {
        let category: ParentAlertCategory
    }

    private(set) var phase: Phase = .preparing {
        didSet {
            if phase != oldValue {
                onPhaseChange?(phase)
            }
        }
    }
    private(set) var activity: Activity = .listening
    /// Lumis letzter Satz (nur für VoiceOver, nicht sichtbar)
    private(set) var lumiLine = ""
    private(set) var storyTitle: String?
    /// Nest-Geschichte, die das Kind sich gewünscht hat. Läuft, sobald das Gespräch endet.
    private(set) var requestedStory: NestStory?
    private(set) var alertNotice: AlertNotice?
    private(set) var childName = ""
    /// Das Mikrofon nimmt gerade wirklich auf
    private(set) var isMicrophoneOpen = false
    /// Grund für `.failed`, damit die Bühne passend reagieren kann
    private(set) var failure: RealtimeFailure?
    /// Zum Antippen, wenn gerade ein Rätsel läuft
    private(set) var riddleChoices: [String] = []

    let timer: SessionTimerManager

    /// Meldet jeden Wechsel der Phase (z. B. an die Vollbild-Bühne).
    @ObservationIgnored var onPhaseChange: ((Phase) -> Void)?

    private let store: LocalMemoryStore
    private let catalog: StoryCatalog
    private let video: LumiVideoEngine
    let mode: RealtimeMode
    /// Welt, in der das Gespräch beginnt
    var startPlace: LumiPlace = .baumhaus
    private let library: LocalModelLibrary
    @ObservationIgnored private var askedAt: Date?
    @ObservationIgnored private var answerSource: AnswerSource = .prepared
    @ObservationIgnored private var session: LumiRealtimeSession?
    @ObservationIgnored private var log: ConversationLog?
    @ObservationIgnored private var child: ChildProfile?
    @ObservationIgnored private var childID: UUID?
    @ObservationIgnored private var farewellReason: SessionTimerPolicy.FarewellReason?
    @ObservationIgnored private var lastDurationSave: TimeInterval = 0
    @ObservationIgnored private var hasLeft = false
    @ObservationIgnored private var storyStartTask: Task<Void, Never>?

    private static let logger = Logger(subsystem: "de.lumi.app", category: "Conversation")
    private static let durationSaveInterval: TimeInterval = 15
    /// Spricht Lumi nach `play_nest_story` nicht mehr, startet die Geschichte nach dieser Zeit trotzdem.
    static let storyStartFallbackSeconds: TimeInterval = 6

    init(
        store: LocalMemoryStore,
        video: LumiVideoEngine,
        mode: RealtimeMode,
        catalog: StoryCatalog = .bundled,
        timer: SessionTimerManager? = nil,
        library: LocalModelLibrary = .shared
    ) {
        self.library = library
        self.store = store
        self.catalog = catalog
        self.video = video
        self.mode = mode
        self.timer = timer ?? SessionTimerManager()
    }

    // MARK: - Start

    func start(childID: UUID?) async {
        guard !hasLeft, !phase.isActive || phase == .preparing else { return }
        phase = .preparing
        failure = nil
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
            block(.notConfigured)
            return
        case .demo(let scene):
            newSession = DemoRealtimeSession(scene: scene)
        case .prepared(let input):
            guard await isLocalInputReady(input) else { return }
            newSession = LocalLumiSession(
                input: input, place: startPlace, childName: child.name, firstMessage: openingLine,
                silenceSeconds: settings.listeningPatienceSeconds, speechRate: settings.speechRate
            )
        case .localModel(let modelID, let input):
            guard let url = library.readyURL(modelID), let prompt = try? LocalPrompt.load() else {
                block(.localModelMissing)
                return
            }
            guard await isLocalInputReady(input) else { return }
            let answerer = LocalAnswerer(runtime: LocalModelRuntime.shared, spec: modelID.spec, prompt: prompt, age: child.age)
            newSession = LocalLumiSession(
                input: input, model: .init(answerer: answerer, url: url), place: startPlace, childName: child.name, firstMessage: openingLine,
                silenceSeconds: settings.listeningPatienceSeconds, speechRate: settings.speechRate,
                usesVerbatimKnowledge: TalkModeStore.shared.usesVerbatimKnowledge
            )
        case .live(let configuration):
            let granted = await AudioSessionManager.requestMicrophoneAccess()
            guard !hasLeft else { return }
            guard granted else {
                phase = .microphoneDenied
                return
            }
            newSession = ElevenLabsLumiSession(
                tokenService: TokenService(configuration: configuration),
                profile: RealtimeSessionProfile(child: child, settings: settings),
                voice: settings.voice,
                firstMessage: openingLine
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
        // Lumis Schnabel folgt ihrer echten Stimme
        newSession.onVoiceLevel = { [weak self] level in
            self?.video.puppetDirector.voice(level)
        }
        // Berührungen erfährt die KI als Hinweis; beim Kitzeln oder Fenster darf Lumi kurz reagieren
        video.puppetDirector.onTouch = { [weak self] zone in
            self?.childTouched(zone)
        }
        video.figure3D?.isInConversation = true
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

    /// Offline mit Mikrofon braucht die Erlaubnis und Apples deutsche Erkennung auf dem Gerät. Tippen braucht nichts.
    private func isLocalInputReady(_ input: LocalInput) async -> Bool {
        guard input == .voice else { return true }
        guard LocalLumiSession.supportsGermanRecognition else {
            block(.localSpeechUnavailable)
            return false
        }
        let hasMicrophone = await AudioSessionManager.requestMicrophoneAccess()
        guard !hasLeft else { return false }
        guard hasMicrophone else {
            phase = .microphoneDenied
            return false
        }
        let mayRecognize = await LocalLumiSession.requestRecognitionAccess()
        guard !hasLeft else { return false }
        guard mayRecognize else {
            block(.localSpeechUnavailable)
            return false
        }
        return true
    }

    /// Das Gespräch kann gar nicht erst beginnen.
    private func block(_ reason: RealtimeFailure) {
        failure = reason
        phase = .failed(reason.childMessage)
    }

    /// Nach einem Fehler erneut verbinden.
    func retry() async {
        guard !phase.isActive else { return }
        phase = .preparing
        await start(childID: childID)
    }

    // MARK: - Eingaben

    /// Antippen statt Sprechen, auch für die festen Vergleichssätze. In allen Modi derselbe Weg wie Gesprochenes.
    func say(_ text: String) {
        guard phase == .live, let session else { return }
        timer.noteActivity()
        askedAt = Date()
        session.sendChildText(text)
        refreshRiddle()
    }

    private func refreshRiddle() {
        riddleChoices = (session as? LocalLumiSession)?.dialogue.pendingRiddle?.auswahl ?? []
    }

    func acknowledgeAlert() {
        alertNotice = nil
        timer.noteActivity()
    }

    /// Bühne wird verlassen (z. B. Elternbereich geöffnet).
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
        case .lumiThinking:
            activity = .lumiThinking
        case .microphone(let isOpen):
            isMicrophoneOpen = isOpen
        case .answered(let source):
            answerSource = source
        case .lumiStartedSpeaking:
            activity = .lumiSpeaking
            if let askedAt {
                ComparisonLog.shared.add(mode: mode.badge, source: answerSource, seconds: Date().timeIntervalSince(askedAt))
            }
            askedAt = nil
            video.switchLoop(to: .speaking)
        case .lumiFinishedSpeaking:
            activity = .listening
            refreshRiddle()
            if !hasGreeted {
                hasGreeted = true
                flushPendingNotes()
            }
            if phase == .closing {
                storyStartTask?.cancel()
                end(closingEndReason)
            } else {
                video.switchLoop(to: .listening)
            }
        case .childStartedSpeaking:
            activity = .childSpeaking
            askedAt = nil
            timer.noteActivity()
            video.switchLoop(to: .listening)
        case .childStoppedSpeaking:
            activity = .listening
            askedAt = Date().addingTimeInterval(-(session?.endOfSpeechDelay ?? 0))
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

        case .move(let move):
            if !video.puppetDirector.perform(move) {
                // Ohne Figur zeigt das Video wenigstens Freude.
                video.react(with: .happy, thenLoop: currentLoop)
            }
            return "ok"

        case .command(let command):
            if !video.puppetDirector.perform(command: command) {
                video.react(with: .happy, thenLoop: currentLoop)
            }
            return "ok"

        case .feel(let emotion, let strength):
            if !video.puppetDirector.feel(emotion, strength: strength) {
                apply(Self.videoMood(for: emotion.puppetMood))
            }
            return "ok"

        case .mix(let mix):
            if !video.puppetDirector.feel(mix: mix),
               let strongest = mix.max(by: { $0.value < $1.value })?.key {
                apply(Self.videoMood(for: strongest.puppetMood))
            }
            return "ok"

        case .behave(let behavior):
            if !video.puppetDirector.behave(behavior) {
                apply(Self.videoMood(for: behavior.fallbackMood))
            }
            return "ok"

        case .travel(let place):
            return onTravelRequest?(place)
                ?? "Verreisen geht gerade nicht, ihr bleibt hier. Sag es dem Kind freundlich und spielt hier weiter."

        case .face(let face):
            if !video.puppetDirector.show(face) {
                apply(Self.videoMood(for: face))
            }
            return "ok"

        case .playNestStory(let storyID):
            return requestStory(id: storyID)

        case .setStoryTitle(let title):
            storyTitle = title
            if let log {
                do {
                    try store.addStoryTitle(title, to: log)
                } catch {
                    Self.logger.error("Geschichtentitel nicht gespeichert: \(error.localizedDescription, privacy: .public)")
                }
            }
            return "Titel ist notiert."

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
            guard requestedStory == nil else { return "Die Nest-Geschichte startet gleich." }
            beginClosing()
            video.react(with: .fallAsleep, thenLoop: .idleLoop)
            return "Die Verabschiedung läuft. Sag nur noch leise Gute Nacht."
        }
    }

    /// `play_nest_story`: Lumi verabschiedet sich mit einem kurzen Satz, danach läuft die Geschichte.
    private func requestStory(id: String?) -> String {
        guard phase == .live || phase == .connecting || phase == .closing else { return "ok" }
        guard let story = id.flatMap(catalog.story(id:)) ?? catalog.stories.randomElement() else {
            return "Gerade gibt es keine Nest-Geschichte. Erzähl stattdessen selbst eine ganz kurze Gute-Nacht-Geschichte."
        }
        requestedStory = story
        storyTitle = story.title
        if let log {
            do {
                try store.addStoryTitle(story.title, to: log)
            } catch {
                Self.logger.error("Geschichtentitel nicht gespeichert: \(error.localizedDescription, privacy: .public)")
            }
        }
        beginClosing()
        storyStartTask?.cancel()
        storyStartTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.storyStartFallbackSeconds))
            guard !Task.isCancelled, let self, self.phase == .closing, self.activity != .lumiSpeaking else { return }
            self.end(.story)
        }
        return "Die Nest-Geschichte „\(story.title)“ startet gleich. Sag höchstens noch einen ganz kurzen, kuscheligen Satz und dann nichts mehr."
    }

    private var currentLoop: LumiClip {
        activity == .lumiSpeaking ? .speaking : .listening
    }

    /// Nächste Video-Stimmung für ein Rive-Gesicht (Rückfall ohne Rive-Datei).
    static func videoMood(for face: LumiPuppetMood) -> LumiMood {
        switch face {
        case .froh, .lachen, .ueberrascht, .wach: .happy
        case .traurig, .schuechtern: .comfort
        case .nachdenklich, .neugierig: .thinking
        case .muede: .sleepy
        case .ruhig: .listening
        }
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
                session?.sendSystemNote(LumiNote(text: "Die Gesprächszeit ist fast vorbei. Verabschiede dich jetzt liebevoll in höchstens zwei kurzen Sätzen und rufe trigger_goodnight auf.", kind: .farewell))
            case .silence:
                session?.sendSystemNote(LumiNote(text: "Das Kind hat lange nichts gesagt. Verabschiede dich leise und liebevoll in einem kurzen Satz und rufe trigger_goodnight auf.", kind: .farewell))
            }
        case .endNow(let reason):
            end(reason == .goodnight ? closingEndReason : reason)
        }
    }

    private var closingEndReason: ConversationEndReason {
        if requestedStory != nil {
            return .story
        }
        switch farewellReason {
        case .timeLimit: return .timeLimit
        case .silence: return .silence
        case nil: return .goodnight
        }
    }

    private func beginClosing() {
        guard phase == .live || phase == .connecting else { return }
        phase = .closing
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

    // MARK: - Hinweise aus Welten und Spielen

    /// Hinweise, die erst nach Lumis Begrüßung gesprochen werden sollen (z. B. „Ihr seid im Wolkenland“).
    private var pendingNotes: [(note: LumiNote, spoken: Bool)] = []
    /// Lumis erster Satz statt der üblichen Begrüßung (z. B. beim Ankommen in einer Spielwelt)
    var openingLine: String?
    /// Die KI möchte mit dem Kind in eine Welt fliegen (`lumi_welt`). Liefert die Rückmeldung für die KI.
    var onTravelRequest: ((LumiPlace) -> String)?
    private var hasGreeted = false

    /// Lumi soll auf etwas reagieren (Welt betreten, Wolke gesammelt, Märchen-Bilder gewählt).
    /// Vor der Begrüßung wird der Hinweis gemerkt und danach gesprochen.
    /// Hinweis an Lumi. `spoken`: Lumi antwortet darauf; sonst nur still als Hintergrund.
    func tellLumi(_ note: LumiNote, spoken: Bool = true) {
        guard !hasLeft else { return }
        if hasGreeted, phase == .live, let session {
            if spoken {
                session.sendSystemNote(note)
            } else {
                session.sendContext(note)
            }
        } else {
            pendingNotes.append((note, spoken))
        }
    }

    private func flushPendingNotes() {
        guard hasGreeted, phase == .live, let session, !pendingNotes.isEmpty else { return }
        for pending in pendingNotes where !pending.spoken {
            session.sendContext(pending.note)
        }
        // Mehrere Hinweise als einer, damit Lumi nur einmal antwortet
        let spoken = pendingNotes.filter { $0.spoken }.map { $0.note }
        if let latest = spoken.last {
            session.sendSystemNote(LumiNote(text: spoken.map(\.text).joined(separator: " "), kind: latest.kind))
        }
        pendingNotes.removeAll()
    }

    // MARK: - Berührungen

    /// Höchstens so oft reagiert Lumi laut auf eine Berührung.
    static let spokenTouchInterval: TimeInterval = 25
    private var lastSpokenTouch: Date?

    private func childTouched(_ zone: LumiTouchZone, now: Date = .now) {
        guard phase.isActive, let note = zone.contextNote else { return }
        let quietEnough = lastSpokenTouch.map { now.timeIntervalSince($0) >= Self.spokenTouchInterval } ?? true
        if zone.invitesSpokenReaction, activity == .listening, quietEnough {
            lastSpokenTouch = now
            session?.sendSystemNote(LumiNote(text: "\(note) Reagiere ganz kurz darauf, höchstens ein fröhlicher halber Satz.", kind: .touch(zone)))
        } else {
            session?.sendContext(LumiNote(text: note, kind: .touch(zone)))
        }
    }

    // MARK: - Ende

    /// Beendet das Gespräch. `finalPhase` ersetzt `.ended(reason)`, z. B. bei einem Fehler.
    private func end(_ reason: ConversationEndReason, finalPhase: Phase? = nil) {
        guard phase.isActive else { return }
        storyStartTask?.cancel()
        storyStartTask = nil
        timer.stop()
        timer.onAction = nil
        timer.onTick = nil
        video.puppetDirector.onTouch = nil
        video.figure3D?.isInConversation = false
        session?.stop()
        session?.onUpdate = nil
        session?.toolHandler = nil
        session = nil
        isMicrophoneOpen = false
        askedAt = nil
        riddleChoices = []
        if let log {
            do {
                try store.finishConversation(log, reason: reason)
            } catch {
                Self.logger.error("Gesprächsende nicht gespeichert: \(error.localizedDescription, privacy: .public)")
            }
        }
        log = nil
        activity = .listening
        video.switchLoop(to: .idleLoop)
        phase = finalPhase ?? .ended(reason)
    }

    private func fail(_ failure: RealtimeFailure) {
        self.failure = failure
        end(.connectionFailed, finalPhase: .failed(failure.childMessage))
    }

    private func resetScreen() {
        activity = .listening
        lumiLine = ""
        storyTitle = nil
        requestedStory = nil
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
