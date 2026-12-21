import AVFoundation
import Foundation
import Speech

/// Half-duplex voice comparison. Recognition explicitly refuses a server fallback.
@MainActor
final class LocalLumiSession: NSObject, LumiRealtimeSession, AVSpeechSynthesizerDelegate {
    var onUpdate: ((RealtimeUpdate) -> Void)?
    var toolHandler: ((LumiToolCall) -> String)?
    var onVoiceLevel: ((Double) -> Void)?

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "de-DE"))
    private let engine = AVAudioEngine()
    private let synth = AVSpeechSynthesizer()
    private let opening: String
    private var recognition: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var silence: Task<Void, Never>?
    private var speechID: ObjectIdentifier?
    private var listeningID: UUID?
    private var lastText = ""
    private var tap = false
    private var stopped = false

    init(firstMessage: String?) {
        opening = firstMessage ?? "Huhu, ich bin Lumi. Möchtest du ein Rätsel, eine Geschichte oder mit mir wegfliegen?"
        super.init()
        synth.delegate = self
    }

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

    func start() async throws {
        guard recognizer?.supportsOnDeviceRecognition == true, recognizer?.isAvailable == true,
              let voice = AVSpeechSynthesisVoice(language: "de-DE") else {
            throw RealtimeFailure.localSpeechUnavailable
        }
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try audio.setActive(true)
        onUpdate?(.connected)
        speak(opening, voice: voice)
    }

    func sendChildText(_ text: String) {
        guard !stopped else { return }
        let reply = LocalLumiDialogue.reply(to: text)
        var message = reply.text
        for tool in reply.tools {
            let feedback = toolHandler?(tool)
            if case .travel = tool, feedback?.hasPrefix("Ihr fliegt jetzt") != true {
                message = feedback?.hasPrefix("Ihr seid schon") == true
                    ? "Da sind wir schon. Schau mal, was du hier entdecken kannst."
                    : "Gerade können wir nicht losfliegen. Wir bleiben noch einen Moment hier."
            }
        }
        speak(message)
    }

    // No persistent conversation history or unconstrained tool generation.
    func sendContext(_ text: String) {}

    func sendSystemNote(_ text: String) {
        guard !stopped else { return }
        if text.contains("trigger_goodnight") {
            _ = toolHandler?(.triggerGoodnight)
            speak("Unsere Zeit ist für heute um. Bis bald!")
        } else if let place = LumiPlace.allCases.sorted(by: { $0.title.count > $1.title.count })
            .first(where: { text.localizedCaseInsensitiveContains($0.title) }) {
            speak(place.welcome)
        }
    }

    func interruptLumi() {
        speechID = nil
        _ = synth.stopSpeaking(at: .immediate)
    }

    func stop() {
        stopped = true
        stopListening()
        interruptLumi()
    }

    private func speak(_ text: String, voice: AVSpeechSynthesisVoice? = nil) {
        guard !stopped, let voice = voice ?? AVSpeechSynthesisVoice(language: "de-DE") else { return }
        stopListening()
        interruptLumi()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        speechID = ObjectIdentifier(utterance)
        onUpdate?(.lumiStartedSpeaking)
        onUpdate?(.lumiText(text))
        synth.speak(utterance)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, !self.stopped, self.speechID == id else { return }
            self.speechID = nil
            self.onUpdate?(.lumiFinishedSpeaking)
            // Handling a finished utterance can synchronously queue a new one or end the session.
            guard !self.stopped, self.speechID == nil else { return }
            self.listen()
        }
    }

    private func listen() {
        guard !stopped, let recognizer, recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            onUpdate?(.failed(.localSpeechUnavailable))
            return
        }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            onUpdate?(.failed(.microphoneUnavailable))
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.contextualStrings = ["Lumi", "Flüsterwald", "Wolkenland", "Märchendorf", "Baumhaus"]
        let id = UUID()
        self.request = request
        listeningID = id
        lastText = ""
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        tap = true
        recognition = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let words = result?.bestTranscription.formattedString
            let finished = result?.isFinal == true
            let failed = error != nil
            Task { @MainActor [weak self] in
                self?.heard(words, finished: finished, failed: failed, id: id)
            }
        }
        do {
            try engine.start()
        } catch {
            stopListening()
            onUpdate?(.failed(.microphoneUnavailable))
        }
    }

    private func heard(_ text: String?, finished: Bool, failed: Bool, id: UUID) {
        guard listeningID == id, !stopped else { return }
        if let text, !text.isEmpty, text != lastText {
            if lastText.isEmpty { onUpdate?(.childStartedSpeaking) }
            lastText = text
            silence?.cancel()
            silence = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(1300))
                guard !Task.isCancelled else { return }
                self?.finishTurn(id)
            }
        }
        if finished || failed {
            if lastText.isEmpty {
                stopListening()
                onUpdate?(.failed(.localSpeechUnavailable))
            } else {
                finishTurn(id)
            }
        }
    }

    private func finishTurn(_ id: UUID) {
        guard listeningID == id, !lastText.isEmpty else { return }
        let text = lastText
        stopListening()
        onUpdate?(.childStoppedSpeaking)
        sendChildText(text)
    }

    private func stopListening() {
        listeningID = nil
        lastText = ""
        silence?.cancel()
        silence = nil
        if engine.isRunning { engine.stop() }
        if tap {
            engine.inputNode.removeTap(onBus: 0)
            tap = false
        }
        request?.endAudio()
        recognition?.cancel()
        recognition = nil
        request = nil
    }
}
