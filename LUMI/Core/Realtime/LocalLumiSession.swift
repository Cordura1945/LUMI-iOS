import AVFoundation
import Foundation
import OSLog
import Speech

/// Wie das Kind offline mit Lumi spricht.
enum LocalInput: Equatable, Sendable {
    case voice
    /// Ohne Mikrofon: Antworten und Wünsche werden angetippt.
    case tap
}

/// Gespräch komplett auf dem Gerät: Apples Spracherkennung (nur lokal), geprüfte Dialogregeln,
/// wahlweise ein lokales Sprachmodell für freie Antworten, und die deutsche iPhone-Stimme.
/// Diese Klasse kennt keine Netzwerkverbindung. Fehlt etwas, meldet sie es, statt online auszuweichen.
/// Zuhören und Sprechen wechseln sich ab, das Mikrofon ist beim Sprechen und Überlegen zu.
@MainActor
final class LocalLumiSession: NSObject, LumiRealtimeSession, AVSpeechSynthesizerDelegate {
    var onUpdate: ((RealtimeUpdate) -> Void)?
    var toolHandler: ((LumiToolCall) -> String)?
    /// Pegel der Originalaufnahmen. Die iPhone-Stimme im Experiment liefert keinen; dann plaudert der Schnabel von selbst.
    var onVoiceLevel: ((Double) -> Void)?

    struct Model {
        let answerer: LocalAnswerer
        let url: URL
    }

    /// Kommt in dieser Zeit kein brauchbarer Satz vom Modell, sagt Lumi den vorbereiteten.
    static let answerTimeout: Duration = .seconds(12)
    /// So viele Wechsel behält Lumi im laufenden Gespräch im Kopf (nur im Arbeitsspeicher).
    static let rememberedTurns = 3
    private static let logger = Logger(subsystem: "de.lumi.app", category: "LocalSession")

    private let input: LocalInput
    private let model: Model?
    private let opening: String?
    private let script = LumiScript.bundled
    private lazy var player = makePlayer()
    private let silenceSeconds: TimeInterval
    private let speechRate: Double
    /// Geprüfte Wissenskarten Wort für Wort sagen, statt sie das Modell umformulieren zu lassen
    private let usesVerbatimKnowledge: Bool

    private(set) var dialogue: LocalLumiDialogue
    private var history: [LocalPrompt.Turn] = []

    private lazy var recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
    private lazy var engine = AVAudioEngine()
    private let synth = AVSpeechSynthesizer()
    /// Einmal pro Gespräch suchen: Die Stimmenliste von iOS ist langsam.
    private lazy var voice = Self.germanVoice()
    private var recognition: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var silence: Task<Void, Never>?
    private var listenSoon: Task<Void, Never>?
    private var listeningID: UUID?
    private var lastText = ""
    /// Lesarten der Spracherkennung für das zuletzt Gehörte, die wahrscheinlichste zuerst
    private var hearings: [String] = []
    private var tapInstalled = false
    private var microphoneIsOpen = false
    private var quickFailures = 0

    /// Laufende Antwort. Alles, was zu einer anderen Nummer gehört, wird verworfen.
    private var turnID = UUID()
    private var answerTask: Task<Void, Never>?
    private var loadTask: Task<Void, Error>?
    private var utterances: [AVSpeechUtterance] = []
    private var turnIsComplete = false
    private var turnHasStarted = false
    private var turnText = ""

    private var audioClaim = 0
    private var observers: [NSObjectProtocol] = []
    private var stopped = false

    init(
        input: LocalInput,
        model: Model? = nil,
        place: LumiPlace = .baumhaus,
        childName: String? = nil,
        firstMessage: String? = nil,
        silenceSeconds: TimeInterval = 1.8,
        speechRate: Double = 1,
        usesVerbatimKnowledge: Bool = false
    ) {
        self.usesVerbatimKnowledge = usesVerbatimKnowledge
        self.input = input
        self.model = model
        self.silenceSeconds = silenceSeconds
        self.speechRate = speechRate
        dialogue = LocalLumiDialogue(place: place, firstRiddle: Int.random(in: 0..<3), childName: childName)
        opening = firstMessage
        super.init()
        synth.delegate = self
    }

    /// Tatsächliche Wartezeit nach dem letzten Wort (Klares beantwortet Lumi schneller)
    private(set) var endOfSpeechDelay: TimeInterval = 0

    private func makePlayer() -> LumiVoicePlayer {
        let player = LumiVoicePlayer(speechRate: speechRate)
        player.onStart = { [weak self] in self?.lumiBeginsToSpeak() }
        player.onEmpty = { [weak self] in self?.finishTurnIfQuiet() }
        player.onLevel = { [weak self] level in self?.onVoiceLevel?(level) }
        return player
    }

    /// Hilft der Spracherkennung bei Lumis eigenen Wörtern und typischen Kinderwünschen.
    static let expectedPhrases = [
        "Lumi", "Flüsterwald", "Wolkenland", "Märchendorf", "Märchenwelt", "Märchenland", "geheimes Baumhaus", "Baumhaus", "Laterne", "Rätsel",
        "flieg in den Flüsterwald", "flieg ins Wolkenland", "flieg ins Märchendorf", "flieg nach Hause",
        "können wir wegfliegen", "können wir irgendwo hinfliegen", "können wir in den Flüsterwald", "können wir ins Wolkenland", "können wir ins Märchendorf",
        "kannst du hüpfen", "kannst du fliegen", "kannst du dich drehen", "kannst du winken", "hüpf mal", "dreh dich", "flieg mal",
        "mach dein Licht aus", "mach dein Licht an", "kannst du dein Licht ausmachen", "kannst du dein Licht anmachen", "Licht aus", "Licht an",
        "erzähl mir eine Geschichte", "erzähl einen Witz", "Gute Nacht"
    ]

    // MARK: - Voraussetzungen

    static var supportsGermanRecognition: Bool {
        SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))?.supportsOnDeviceRecognition == true
    }

    static func requestRecognitionAccess() async -> Bool {
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        }
        return SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    /// Beste installierte deutsche Stimme (Premium vor Erweitert vor Standard).
    static func germanVoice() -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "de-DE" && !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.identifier.contains("eloquence") }
            .max { $0.quality.rawValue < $1.quality.rawValue }
            ?? AVSpeechSynthesisVoice(language: "de-DE")
    }

    // MARK: - LumiRealtimeSession

    func start() async throws {
        guard !stopped else { return }
        // `isAvailable` hängt auch vom Netz ab und ist im Flugmodus kein verlässliches Zeichen. Es zählt nur die lokale Erkennung.
        if input == .voice, recognizer?.supportsOnDeviceRecognition != true {
            throw RealtimeFailure.localSpeechUnavailable
        }
        audioClaim = AudioSessionManager.claim()
        let input = input
        do {
            // Das Umschalten des Tons dauert spürbar und würde Lumis Bewegung anhalten: nicht auf dem Hauptthread.
            try await Task.detached(priority: .userInitiated) {
                let audio = AVAudioSession.sharedInstance()
                switch input {
                case .voice: try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
                case .tap: try audio.setCategory(.playback, mode: .spokenAudio)
                }
                try audio.setActive(true)
            }.value
        } catch {
            Self.logger.error("Ton nicht verfügbar: \(error.localizedDescription, privacy: .public)")
            throw RealtimeFailure.localSpeechUnavailable
        }
        guard !stopped else {
            AudioSessionManager.endConversation(claim: audioClaim)
            return
        }
        observeAudio()
        startLoadingModel()
        onUpdate?(.connected)
        speakAll([opening ?? dialogue.line(.greeting)])
    }

    func sendChildText(_ text: String) {
        guard !stopped else { return }
        let reply = dialogue.respond(to: text)
        var message = reply.text
        // Die iPhone-Stimme im Experiment redet das Kind nicht an, es gibt nur Aufnahmen mit Lumis Stimme.
        var address = model == nil ? reply.address : nil
        beginTurn()
        for tool in reply.tools {
            let feedback = toolHandler?(tool)
            guard !stopped else { return }
            if case .travel = tool, feedback?.hasPrefix("Ihr fliegt jetzt") != true {
                address = nil
                message = feedback?.hasPrefix("Ihr seid schon") == true
                    ? dialogue.line(.alreadyThere)
                    : dialogue.line(.cannotFly)
            }
        }
        if reply.isOpen, let model, !(usesVerbatimKnowledge && reply.knowledge != nil) {
            answerFreely(child: text, knowledge: reply.knowledge, fallback: message, limit: .talk, model: model)
        } else {
            onUpdate?(.answered(.prepared))
            remember(child: text, lumi: message)
            if let address { say(address) }
            say(message)
            completeTurn()
        }
    }

    func sendContext(_ note: LumiNote) {
        if case .arrival(let place) = note.kind {
            dialogue.place = place
        }
    }

    func sendSystemNote(_ note: LumiNote) {
        guard !stopped else { return }
        switch note.kind {
        case .arrival(let place):
            dialogue.place = place
            speakAll([place.welcome])
        case .touch(let zone):
            speakAll([dialogue.line(zone == .belly ? .tickle : zone == .head ? .stroke : .window)])
        case .say(let sentence):
            speakAll([sentence])
        case .farewell:
            _ = toolHandler?(.triggerGoodnight)
            guard !stopped else { return }
            speakAll([dialogue.line(.timeUp)])
        case .world(let event):
            respond(to: event)
        }
    }

    private func respond(to event: LumiWorldEvent) {
        switch event {
        case .cloudCollected(let count):
            speakAll([dialogue.line(count >= 3 ? .allClouds : .cloud)])
        case .leafLifted(let frog):
            speakAll([dialogue.line(frog ? .leafFrog : .leafDrop)])
        case .telescope(let animal):
            speakAll([script.telescope(animal)])
        case .fairyTale(let things):
            let tale = script.fairyTale(with: things)
            guard let model else {
                speakAll(tale)
                return
            }
            beginTurn()
            answerFreely(
                child: "Erzähl mir ein ruhiges kleines Märchen mit sechs bis acht kurzen Sätzen. Darin kommen vor: \(things.joined(separator: ", ")). Es soll gut ausgehen.",
                knowledge: nil,
                fallback: tale.joined(separator: " "), limit: .story, model: model
            )
        }
    }

    func interruptLumi() {
        answerTask?.cancel()
        answerTask = nil
        turnID = UUID()
        utterances.removeAll()
        turnIsComplete = false
        turnHasStarted = false
        player.stop()
        if synth.isSpeaking {
            _ = synth.stopSpeaking(at: .immediate)
        }
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        stopListening()
        interruptLumi()
        loadTask?.cancel()
        history.removeAll()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        AudioSessionManager.endConversation(claim: audioClaim)
    }

    // MARK: - Lokales Modell

    private func startLoadingModel() {
        guard let model else { return }
        loadTask = Task { [weak self] in
            do {
                try await model.answerer.runtime.load(model.answerer.spec, from: model.url)
            } catch {
                Self.logger.error("Modell nicht geladen: \(String(describing: error), privacy: .public)")
                if let self, !self.stopped, !Task.isCancelled {
                    self.onUpdate?(.failed(.localModelFailed))
                }
                throw error
            }
        }
    }

    private func answerFreely(child: String, knowledge: String?, fallback: String, limit: LumiReplyGuard.Limit, model: Model) {
        onUpdate?(.lumiThinking)
        let turn = turnID
        let place = dialogue.place
        let history = history

        answerTask = Task { [weak self, loadTask] in
            var sentences: [String] = []
            let timeout = Task { [weak self] in
                try? await Task.sleep(for: Self.answerTimeout)
                guard !Task.isCancelled, let self, self.turnID == turn, !self.turnHasText else { return }
                self.answerTask?.cancel()
                self.finishAnswer(turn: turn, child: child, sentences: [], fallback: fallback)
            }
            defer { timeout.cancel() }
            do {
                try await loadTask?.value
                for try await event in model.answerer.answer(to: child, knowledge: knowledge, place: place, history: history, limit: limit) {
                    guard let self, self.turnID == turn, !self.stopped else { return }
                    if case .sentence(let sentence) = event {
                        if sentences.isEmpty { self.onUpdate?(.answered(.localModel)) }
                        sentences.append(sentence)
                        self.say(sentence)
                    }
                }
            } catch {
                Self.logger.error("Antwort abgebrochen: \(String(describing: error), privacy: .public)")
            }
            guard !Task.isCancelled else { return }
            self?.finishAnswer(turn: turn, child: child, sentences: sentences, fallback: fallback)
        }
    }

    private var turnHasText: Bool { !turnText.isEmpty }

    private func finishAnswer(turn: UUID, child: String, sentences: [String], fallback: String) {
        guard turnID == turn, !stopped else { return }
        if sentences.isEmpty {
            onUpdate?(.answered(.fallback))
            say(fallback)
        }
        let spoken = sentences.isEmpty ? [fallback] : sentences
        dialogue.noteSpoken(sentences.isEmpty ? LocalLumiSession.sentences(in: fallback) : sentences)
        remember(child: child, lumi: spoken.joined(separator: " "))
        completeTurn()
    }

    private static func sentences(in text: String) -> [String] {
        var splitter = SentenceSplitter()
        let complete = splitter.feed(text)
        return (complete + [splitter.finish(keepFragment: true)].compactMap { $0 }).map(LumiReplyGuard.clean)
    }

    private func remember(child: String, lumi: String) {
        history.append(LocalPrompt.Turn(child: String(child.prefix(LocalAnswerer.maxChildCharacters)), lumi: String(lumi.prefix(400))))
        history = Array(history.suffix(Self.rememberedTurns))
    }

    // MARK: - Sprechen

    private func beginTurn() {
        stopListening()
        interruptLumi()
        turnText = ""
    }

    private func speakAll(_ texts: [String]) {
        guard !stopped else { return }
        beginTurn()
        texts.forEach(say)
        completeTurn()
    }

    /// Hängt einen Satz an die laufende Antwort an.
    private func say(_ text: String) {
        guard !stopped, !text.isEmpty else { return }
        turnText = turnText.isEmpty ? text : "\(turnText) \(text)"
        onUpdate?(.lumiText(turnText))
        // Ohne Sprachmodell spricht Lumi immer mit ihrer Originalstimme (Tests sichern, dass jede Aufnahme da ist).
        if model == nil {
            if let url = LumiScript.recording(for: text), player.enqueue(url) { return }
            Self.logger.error("Aufnahme fehlt: \(LumiScript.recordingName(for: text), privacy: .public)")
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * Float(0.9 * speechRate)
        utterance.pitchMultiplier = 1.08
        utterances.append(utterance)
        synth.speak(utterance)
    }

    private func completeTurn() {
        turnIsComplete = true
        finishTurnIfQuiet()
    }

    private func finishTurnIfQuiet() {
        guard !stopped, turnIsComplete, utterances.isEmpty, player.isEmpty else { return }
        let turn = turnID
        turnIsComplete = false
        turnHasStarted = false
        onUpdate?(.lumiFinishedSpeaking)
        // Die Meldung kann das Gespräch beenden oder gleich den nächsten Satz auslösen.
        guard !stopped, turnID == turn, input == .voice else { return }
        listenAfterPause()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, self.utterances.contains(where: { ObjectIdentifier($0) == id }) else { return }
            self.lumiBeginsToSpeak()
        }
    }

    private func lumiBeginsToSpeak() {
        guard !stopped, !turnHasStarted else { return }
        turnHasStarted = true
        onUpdate?(.lumiStartedSpeaking)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        utteranceEnded(ObjectIdentifier(utterance))
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        utteranceEnded(ObjectIdentifier(utterance))
    }

    private nonisolated func utteranceEnded(_ id: ObjectIdentifier) {
        Task { @MainActor [weak self] in
            guard let self, !self.stopped,
                  let index = self.utterances.firstIndex(where: { ObjectIdentifier($0) == id }) else { return }
            self.utterances.remove(at: index)
            self.finishTurnIfQuiet()
        }
    }

    // MARK: - Zuhören

    /// Kurz warten, damit Lumi nicht den Nachhall ihrer eigenen Stimme hört.
    private func listenAfterPause(_ pause: Duration = .milliseconds(200)) {
        listenSoon?.cancel()
        listenSoon = Task { @MainActor [weak self] in
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            self?.listen()
        }
    }

    private func listen() {
        guard !stopped, input == .voice, listeningID == nil, utterances.isEmpty, player.isEmpty else { return }
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            onUpdate?(.failed(.localSpeechUnavailable))
            return
        }
        let node = engine.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            onUpdate?(.failed(.localSpeechUnavailable))
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        // Verbindlich: Apple darf die Aufnahme nicht an einen Server schicken.
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.contextualStrings = Self.expectedPhrases
        let id = UUID()
        let startedAt = ContinuousClock.now
        self.request = request
        listeningID = id
        lastText = ""
        Self.installTap(on: node, format: format, request: request)
        tapInstalled = true
        recognition = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let words = result.map { [$0.bestTranscription.formattedString] + $0.transcriptions.map(\.formattedString) } ?? []
            let isFinal = result?.isFinal == true
            let failure = error.map { $0 as NSError }
            let domain = failure?.domain
            Task { @MainActor [weak self] in
                self?.heard(words, isFinal: isFinal, errorDomain: domain, id: id, startedAt: startedAt)
            }
        }
        do {
            try engine.start()
            setMicrophone(open: true)
        } catch {
            stopListening()
            onUpdate?(.failed(.localSpeechUnavailable))
        }
    }

    /// Außerhalb des Main-Actors, weil der Block auf dem Audio-Thread läuft.
    private nonisolated static func installTap(on node: AVAudioInputNode, format: AVAudioFormat, request: SFSpeechAudioBufferRecognitionRequest) {
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    private func heard(_ candidates: [String], isFinal: Bool, errorDomain: String?, id: UUID, startedAt: ContinuousClock.Instant) {
        guard listeningID == id, !stopped else { return }
        if let text = candidates.first, !text.isEmpty, text != lastText {
            if lastText.isEmpty { onUpdate?(.childStartedSpeaking) }
            lastText = text
            hearings = candidates
            quickFailures = 0
            silence?.cancel()
            let pause = dialogue.pause(after: dialogue.bestHearing(of: hearings), patience: silenceSeconds)
            endOfSpeechDelay = pause
            silence = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(pause))
                guard !Task.isCancelled else { return }
                self?.finishListening(id)
            }
        }
        guard isFinal || errorDomain != nil else { return }
        if !lastText.isEmpty {
            finishListening(id)
            return
        }
        stopListening()
        // „kLSRErrorDomain“: Diktierfunktion aus oder deutsches Sprachpaket fehlt. Das ändert sich nicht von selbst.
        if errorDomain == "kLSRErrorDomain" {
            onUpdate?(.failed(.localSpeechUnavailable))
            return
        }
        // Sonst hat nur niemand etwas gesagt: ruhig weiter zuhören. Scheitert es sofort und mehrfach, ist wirklich etwas kaputt.
        quickFailures = startedAt.duration(to: .now) < .seconds(1) ? quickFailures + 1 : 0
        if quickFailures >= 3 {
            onUpdate?(.failed(.localSpeechUnavailable))
        } else {
            listenAfterPause(.milliseconds(400))
        }
    }

    private func finishListening(_ id: UUID) {
        guard listeningID == id, !lastText.isEmpty else { return }
        let text = dialogue.bestHearing(of: hearings)
        stopListening()
        onUpdate?(.childStoppedSpeaking)
        sendChildText(text)
    }

    private func stopListening() {
        listenSoon?.cancel()
        listenSoon = nil
        listeningID = nil
        lastText = ""
        hearings = []
        silence?.cancel()
        silence = nil
        if tapInstalled {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        request?.endAudio()
        recognition?.cancel()
        recognition = nil
        request = nil
        setMicrophone(open: false)
    }

    private func setMicrophone(open: Bool) {
        guard open != microphoneIsOpen else { return }
        microphoneIsOpen = open
        onUpdate?(.microphone(open))
    }

    // MARK: - Anruf, Siri, Kopfhörer

    private func observeAudio() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let began = raw == AVAudioSession.InterruptionType.began.rawValue
            Task { @MainActor [weak self] in self?.audioInterrupted(began: began) }
        })
        guard input == .voice else { return }
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.listeningID != nil else { return }
                self.stopListening()
                self.listenAfterPause(.milliseconds(400))
            }
        })
    }

    private func audioInterrupted(began: Bool) {
        guard !stopped else { return }
        if began {
            stopListening()
            interruptLumi()
            onUpdate?(.lumiFinishedSpeaking)
        } else if input == .voice {
            try? AVAudioSession.sharedInstance().setActive(true)
            listenAfterPause(.milliseconds(400))
        }
    }
}
