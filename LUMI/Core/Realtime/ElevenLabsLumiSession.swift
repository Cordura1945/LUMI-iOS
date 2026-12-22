import Combine
import ElevenLabs
import Foundation
import OSLog

/// Live-Gespräch mit Lumis ElevenLabs-Agenten (Sprache rein, Sprache raus, über WebRTC).
///
/// Ablauf: kurzlebigen Gesprächs-Token vom eigenen Token-Server holen → Gespräch mit dem Agenten
/// starten (Stimme und Tempo aus dem Elternbereich, Alter und Themen als Prompt-Variablen) →
/// Lumis Sprechzustand und die Bildschirm-Signale (Client-Tools) an die Oberfläche geben.
/// System-Prompt, Werkzeuge und Datenschutz (keine Aufnahmen, Zero-Retention) liegen fest im Agenten.
@MainActor
final class ElevenLabsLumiSession: LumiRealtimeSession {
    var onUpdate: ((RealtimeUpdate) -> Void)?
    var toolHandler: ((LumiToolCall) -> String)?
    var onVoiceLevel: ((Double) -> Void)?

    /// So oft geht Lumis Stimmpegel an die Figur (Schnabel).
    static let voiceLevelHz: Double = 30

    /// Werkzeuge, die der Agent in der App aufrufen darf (siehe tools/elevenlabs/setup_agent.py).
    static let clientToolNames = [
        "set_mood",
        "lumi_bewegung",
        "lumi_gefuehl",
        "lumi_verhalten",
        "lumi_welt",
        "lumi_gesicht",
        "set_story_title",
        "remember_fact",
        "alert_parents",
        "play_nest_story",
        "trigger_goodnight",
    ]

    /// VAD-Schwellen mit Abstand, damit kurzes Rauschen nicht hin und her schaltet.
    static let childSpeechStartScore = 0.7
    static let childSpeechStopScore = 0.3

    private static let logger = Logger(subsystem: "de.lumi.app", category: "ElevenLabsSession")

    private let tokenService: TokenService
    private let profile: RealtimeSessionProfile
    private let voice: LumiVoice
    private let client: ConversationClient
    private var subscriptions = Set<AnyCancellable>()
    private let voiceMonitor = LumiVoiceLevelMonitor()
    private var voiceTask: Task<Void, Never>?

    private var isStopped = false
    private var isConnected = false
    /// Diese Sitzung darf den Ton nur zurücksetzen, solange ihn niemand anderes übernommen hat.
    private var audioClaim = 0
    private var lumiIsSpeaking = false
    private var childIsSpeaking = false

    /// Lumis erster Satz statt der Begrüßung des Agenten (z. B. beim Ankommen in einer Spielwelt)
    private let firstMessage: String?

    init(tokenService: TokenService, profile: RealtimeSessionProfile, voice: LumiVoice, firstMessage: String? = nil) {
        self.firstMessage = firstMessage
        self.tokenService = tokenService
        self.profile = profile
        self.voice = voice
        self.client = ConversationClient(logLevel: .warning)
    }

    // MARK: - LumiRealtimeSession

    func start() async throws {
        let grant: ConversationGrant
        do {
            grant = try await tokenService.fetchGrant(for: profile)
        } catch {
            Self.logger.error("Gesprächs-Token konnte nicht geholt werden: \(String(describing: error), privacy: .public)")
            throw RealtimeFailure.tokenUnavailable
        }
        guard !isStopped else { return }

        audioClaim = AudioSessionManager.claim()
        client.callbacks = makeCallbacks()
        client.addAgentAudioObserver(voiceMonitor)
        observeAgentState()

        let config = ConversationConfig(
            agentOverrides: firstMessage.map { AgentOverrides(firstMessage: $0) },
            ttsOverrides: TTSOverrides(voiceId: voice.elevenLabsVoiceID, speed: profile.speechRate),
            dynamicVariables: grant.dynamicVariables.mapValues { DynamicVariableValue.string($0) }
        )

        do {
            _ = try await client.startVoiceConversation(.conversationToken(grant.conversationToken), config: config)
        } catch let error as ConversationError {
            Self.logger.error("Gespräch konnte nicht starten: \(error.localizedDescription, privacy: .public)")
            await shutDownAfterFailedStart()
            if case .microphoneFailed = error {
                throw RealtimeFailure.microphoneUnavailable
            }
            throw RealtimeFailure.connectionLost
        } catch {
            Self.logger.error("Gespräch konnte nicht starten: \(error.localizedDescription, privacy: .public)")
            await shutDownAfterFailedStart()
            throw RealtimeFailure.connectionLost
        }

        guard !isStopped else {
            await client.endConversation()
            return
        }
        isConnected = true
        onUpdate?(.connected)
        onUpdate?(.microphone(true))
        startVoiceLevels()
    }

    /// Gibt den Pegel von Lumis Stimme regelmäßig weiter, auch Nullen in Pausen (dann schließt sich der Schnabel).
    private func startVoiceLevels() {
        voiceTask?.cancel()
        voiceTask = Task { @MainActor [weak self] in
            let interval = Duration.milliseconds(Int(1000 / Self.voiceLevelHz))
            var wasQuiet = true
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                guard let self, self.isConnected, !self.isStopped else { return }
                let level = self.voiceMonitor.sample()
                let quiet = level < 0.01
                if !(quiet && wasQuiet) {
                    self.onVoiceLevel?(level)
                }
                wasQuiet = quiet
            }
        }
    }

    func sendChildText(_ text: String) {
        guard isConnected, !isStopped else { return }
        Task { [client] in
            try? await client.sendMessage(text)
        }
    }

    /// Hinweise stehen in eckigen Klammern; der Agenten-Prompt sagt Lumi, sie zu befolgen, ohne sie vorzulesen.
    func sendSystemNote(_ note: LumiNote) {
        guard isConnected, !isStopped else { return }
        Task { [client] in
            try? await client.sendMessage("[\(note.text)]")
        }
    }

    func sendContext(_ note: LumiNote) {
        guard isConnected, !isStopped else { return }
        Task { [client] in
            try? await client.updateContext(note.text)
        }
    }

    func interruptLumi() {
        guard isConnected, !isStopped else { return }
        Task { [client] in
            try? await client.interruptAgent()
        }
    }

    func stop() {
        guard !isStopped else { return }
        isStopped = true
        isConnected = false
        voiceTask?.cancel()
        voiceTask = nil
        voiceMonitor.reset()
        client.removeAgentAudioObserver(voiceMonitor)
        subscriptions.removeAll()
        client.callbacks = ConversationCallbacks()
        Task { [client, audioClaim] in
            await client.endConversation()
            // Das Auflegen dauert etwas; läuft inzwischen schon eine Geschichte oder ein Offline-Gespräch, bleibt deren Ton.
            AudioSessionManager.endConversation(claim: audioClaim)
        }
    }

    // MARK: - Meldungen des Agenten

    private func makeCallbacks() -> ConversationCallbacks {
        var tools: [String: ClientToolHandler] = [:]
        for name in Self.clientToolNames {
            tools[name] = { [weak self] event in
                guard let self else { return .result("ok") }
                return .result(self.runTool(event))
            }
        }

        return ConversationCallbacks(
            onDisconnect: { [weak self] reason in
                Task { @MainActor in
                    self?.handleDisconnect(reason)
                }
            },
            onAgentResponse: { [weak self] text, _ in
                Task { @MainActor in
                    guard let self, !self.isStopped else { return }
                    self.onUpdate?(.lumiText(text))
                }
            },
            onVadScore: { [weak self] score in
                Task { @MainActor in
                    self?.handleVadScore(score)
                }
            },
            clientTools: tools,
            onUnhandledClientToolCall: { event in
                .result(LumiToolError.unknownTool(event.toolName).modelFeedback)
            }
        )
    }

    private func observeAgentState() {
        client.$agentState
            .removeDuplicates()
            .sink { [weak self] state in
                self?.handleAgentState(state)
            }
            .store(in: &subscriptions)
    }

    private func handleAgentState(_ state: AgentState) {
        guard !isStopped else { return }
        switch state {
        case .speaking:
            guard !lumiIsSpeaking else { return }
            lumiIsSpeaking = true
            onUpdate?(.answered(.online))
            onUpdate?(.lumiStartedSpeaking)
        case .listening:
            guard lumiIsSpeaking else { return }
            lumiIsSpeaking = false
            onUpdate?(.lumiFinishedSpeaking)
        case .thinking:
            break
        }
    }

    private func handleVadScore(_ score: Double) {
        guard isConnected, !isStopped else { return }
        if !childIsSpeaking, score >= Self.childSpeechStartScore {
            childIsSpeaking = true
            onUpdate?(.childStartedSpeaking)
        } else if childIsSpeaking, score <= Self.childSpeechStopScore {
            childIsSpeaking = false
            onUpdate?(.childStoppedSpeaking)
        }
    }

    private func handleDisconnect(_ reason: EndReason) {
        guard !isStopped else { return }
        isConnected = false
        if lumiIsSpeaking {
            lumiIsSpeaking = false
            onUpdate?(.lumiFinishedSpeaking)
        }
        guard !isStopped else { return }
        switch reason {
        case .userEnded:
            break
        case .agentEnded(let details), .error(let details):
            Self.logger.notice("Gespräch beendet: \(details.message ?? "ohne Angabe", privacy: .public)")
            onUpdate?(.failed(.connectionLost))
        }
    }

    /// Prüft den Aufruf wie jedes Bildschirm-Signal und gibt die Rückmeldung an den Agenten zurück.
    private func runTool(_ event: ClientToolCallEvent) -> String {
        guard !isStopped else { return "Das Gespräch ist schon beendet." }
        let arguments = String(data: event.parametersData, encoding: .utf8) ?? "{}"
        do {
            let call = try LumiToolParser.parse(name: event.toolName, arguments: arguments)
            return toolHandler?(call) ?? "ok"
        } catch let error as LumiToolError {
            Self.logger.notice("Tool-Call abgelehnt: \(event.toolName, privacy: .public)")
            return error.modelFeedback
        } catch {
            return LumiToolError.invalidArguments("Unbekannter Fehler.").modelFeedback
        }
    }

    private func shutDownAfterFailedStart() async {
        client.removeAgentAudioObserver(voiceMonitor)
        subscriptions.removeAll()
        await client.endConversation()
        AudioSessionManager.endConversation(claim: audioClaim)
    }
}
