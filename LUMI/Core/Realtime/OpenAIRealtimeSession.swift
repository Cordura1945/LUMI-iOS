import Foundation
import OSLog

/// Live-Gespräch über WebSocket mit dem Realtime-Modell.
///
/// Ablauf: Ephemeral Token vom eigenen Server holen → WebSocket mit dem Token öffnen →
/// Mikrofon streamen, Lumis Stimme abspielen, Tool-Calls an die Oberfläche geben.
/// Der Token-Server hat Lumis System-Prompt, Stimme und Tools bereits fest in die Sitzung geschrieben.
@MainActor
final class OpenAIRealtimeSession: LumiRealtimeSession {
    var onUpdate: ((RealtimeUpdate) -> Void)?
    var toolHandler: ((LumiToolCall) -> String)?

    private static let logger = Logger(subsystem: "de.lumi.app", category: "RealtimeSession")

    private let tokenService: TokenService
    private let profile: RealtimeSessionProfile
    private let urlSession: URLSession
    private let audio = RealtimeAudioPipeline()

    private var socket: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?

    private var isReady = false
    private var isStopped = false
    private var lumiIsSpeaking = false
    private var responseInProgress = false
    private var responseHasAudio = false
    private var toolOutputsSent = false
    private var needsResponseAfterCurrent = false
    private var awaitingPlaybackDrain = false
    private var currentAudioItemID: String?
    private var transcriptItemID: String?
    private var transcript = ""

    init(tokenService: TokenService, profile: RealtimeSessionProfile, urlSession: URLSession = .shared) {
        self.tokenService = tokenService
        self.profile = profile
        self.urlSession = urlSession
    }

    // MARK: - LumiRealtimeSession

    func start() async throws {
        let token: RealtimeToken
        do {
            token = try await tokenService.fetchToken(for: profile)
        } catch {
            Self.logger.error("Token konnte nicht geholt werden: \(String(describing: error), privacy: .public)")
            throw RealtimeFailure.tokenUnavailable
        }
        guard !isStopped else { return }

        do {
            try AudioSessionManager.configureForConversation()
            try audio.start()
        } catch {
            Self.logger.error("Audio konnte nicht starten: \(error.localizedDescription, privacy: .public)")
            audio.stop()
            AudioSessionManager.endConversation()
            throw RealtimeFailure.microphoneUnavailable
        }

        var request = URLRequest(url: token.websocketURL)
        request.setValue("Bearer \(token.value)", forHTTPHeaderField: "Authorization")
        let socket = urlSession.webSocketTask(with: request)
        socket.maximumMessageSize = 16 * 1_024 * 1_024
        self.socket = socket

        audio.onCapturedAudio = { [weak socket] pcm16 in
            let message = RealtimeClientEvent.appendAudio(pcm16).jsonString
            socket?.send(.string(message)) { _ in }
        }
        audio.onPlaybackDrained = { [weak self] in
            Task { @MainActor in
                self?.playbackDrained()
            }
        }

        socket.resume()
        receiveTask = Task { [weak self] in
            await self?.receiveLoop(socket)
        }
    }

    func sendChildText(_ text: String) {
        interruptLumi()
        send(.childText(text))
        requestResponse()
    }

    func sendSystemNote(_ text: String) {
        send(.systemNote(text))
        requestResponse()
    }

    func interruptLumi() {
        let wasSpeaking = lumiIsSpeaking || audio.hasPendingPlayback
        let playedMilliseconds = audio.interruptPlayback()
        if wasSpeaking, let itemID = currentAudioItemID {
            send(.truncate(itemID: itemID, audioEndMilliseconds: playedMilliseconds))
        }
        if responseInProgress {
            send(.cancelResponse)
        }
        currentAudioItemID = nil
        awaitingPlaybackDrain = false
        if lumiIsSpeaking {
            lumiIsSpeaking = false
        }
    }

    func stop() {
        guard !isStopped else { return }
        isStopped = true
        audio.setCaptureEnabled(false)
        audio.onCapturedAudio = nil
        audio.onPlaybackDrained = nil
        audio.stop()
        receiveTask?.cancel()
        receiveTask = nil
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        AudioSessionManager.endConversation()
    }

    // MARK: - Empfang

    private func receiveLoop(_ socket: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            do {
                let message = try await socket.receive()
                switch message {
                case .string(let text):
                    handle(RealtimeServerEvent.parse(Data(text.utf8)))
                case .data(let data):
                    handle(RealtimeServerEvent.parse(data))
                @unknown default:
                    continue
                }
            } catch {
                if !isStopped {
                    Self.logger.error("Verbindung verloren: \(error.localizedDescription, privacy: .public)")
                    onUpdate?(.failed(.connectionLost))
                }
                return
            }
        }
    }

    private func handle(_ event: RealtimeServerEvent) {
        guard !isStopped else { return }

        switch event {
        case .sessionReady:
            guard !isReady else { return }
            isReady = true
            audio.setCaptureEnabled(true)
            onUpdate?(.connected)
            // Lumi begrüßt das Kind zuerst.
            requestResponse()

        case .speechStarted:
            // Barge-In: Das Kind spricht – Lumi verstummt sofort.
            let wasSpeaking = lumiIsSpeaking || audio.hasPendingPlayback
            let playedMilliseconds = audio.interruptPlayback()
            if wasSpeaking, let itemID = currentAudioItemID {
                send(.truncate(itemID: itemID, audioEndMilliseconds: playedMilliseconds))
            }
            currentAudioItemID = nil
            lumiIsSpeaking = false
            awaitingPlaybackDrain = false
            onUpdate?(.childStartedSpeaking)

        case .speechStopped:
            onUpdate?(.childStoppedSpeaking)

        case .responseCreated:
            responseInProgress = true
            responseHasAudio = false
            toolOutputsSent = false

        case .audioDelta(let itemID, let pcm16):
            if itemID != currentAudioItemID {
                currentAudioItemID = itemID
                audio.beginNewItem()
            }
            responseHasAudio = true
            audio.enqueuePlayback(pcm16)
            if !lumiIsSpeaking {
                lumiIsSpeaking = true
                onUpdate?(.lumiStartedSpeaking)
            }

        case .transcriptDelta(let itemID, let text):
            if itemID != transcriptItemID {
                transcriptItemID = itemID
                transcript = ""
            }
            transcript += text
            onUpdate?(.lumiText(transcript))

        case .transcriptDone(let itemID, let text):
            transcriptItemID = itemID
            transcript = text
            onUpdate?(.lumiText(text))

        case .functionCall(let callID, let name, let arguments):
            let output: String
            do {
                let call = try LumiToolParser.parse(name: name, arguments: arguments)
                output = toolHandler?(call) ?? "ok"
            } catch let error as LumiToolError {
                Self.logger.notice("Tool-Call abgelehnt: \(name, privacy: .public)")
                output = error.modelFeedback
            } catch {
                output = LumiToolError.invalidArguments("Unbekannter Fehler.").modelFeedback
            }
            send(.functionOutput(callID: callID, output: output))
            toolOutputsSent = true

        case .responseDone(_, let status):
            responseInProgress = false
            // Hat Lumi nur Bildschirm-Signale geschickt und noch nichts gesagt, darf sie jetzt sprechen.
            let needsFollowUp = (toolOutputsSent && !responseHasAudio && status == "completed") || needsResponseAfterCurrent
            toolOutputsSent = false
            needsResponseAfterCurrent = false
            if needsFollowUp {
                requestResponse()
                return
            }
            awaitingPlaybackDrain = true
            finishTurnIfPossible()

        case .error(let message):
            // Fehler wie „keine aktive Antwort zum Abbrechen“ sind harmlos; die Verbindung bleibt bestehen.
            Self.logger.notice("Realtime-Hinweis: \(message, privacy: .public)")

        case .ignored:
            break
        }
    }

    private func playbackDrained() {
        finishTurnIfPossible()
    }

    private func finishTurnIfPossible() {
        guard awaitingPlaybackDrain, !responseInProgress, !audio.hasPendingPlayback else { return }
        awaitingPlaybackDrain = false
        lumiIsSpeaking = false
        onUpdate?(.lumiFinishedSpeaking)
    }

    // MARK: - Senden

    private func requestResponse() {
        if responseInProgress {
            needsResponseAfterCurrent = true
        } else {
            responseInProgress = true
            send(.createResponse)
        }
    }

    private func send(_ event: RealtimeClientEvent) {
        guard let socket, !isStopped else { return }
        socket.send(.string(event.jsonString)) { [weak self] error in
            guard let error else { return }
            Task { @MainActor in
                guard let self, !self.isStopped else { return }
                Self.logger.error("Senden fehlgeschlagen: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
