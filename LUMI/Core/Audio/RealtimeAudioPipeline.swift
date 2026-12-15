import AVFoundation
import OSLog

/// Audio-Strecke des Live-Gesprächs auf Basis von `AVAudioEngine`.
///
/// - Mikrofon → PCM16, 24 kHz, mono (Format des Realtime-Modells)
/// - PCM16, 24 kHz → Lautsprecher über einen `AVAudioPlayerNode`, dahinter `AVAudioUnitTimePitch`:
///   Lumis Stimme klingt dadurch hoch und niedlich (+7 Halbtöne), bei gleichem Tempo und ohne Verzögerung.
/// - Voice Processing (Echo-Unterdrückung) ist aktiv, damit Lumi sich nicht selbst hört
///   und das Kind sie jederzeit unterbrechen kann.
///
/// Mikrofon-Rückrufe kommen auf dem Audio-Thread an; gemeinsam genutzte Zähler sind per Lock geschützt.
final class RealtimeAudioPipeline: @unchecked Sendable {
    enum PipelineError: LocalizedError {
        case microphoneUnavailable
        case converterUnavailable

        var errorDescription: String? {
            switch self {
            case .microphoneUnavailable: "Das Mikrofon ist nicht verfügbar."
            case .converterUnavailable: "Das Audioformat des Mikrofons wird nicht unterstützt."
            }
        }
    }

    static let sampleRate: Double = 24_000
    /// Tonhöhe von Lumis Live-Stimme in Cent (100 Cent = 1 Halbton). Von Hans gewählt: +7 Halbtöne.
    /// Muss zu `PITCH_SEMITONES` in `tools/story-audio/generate_story_audio.py` passen.
    static let voicePitchCents: Float = 700

    /// Erhält PCM16-Blöcke (24 kHz, mono, Little Endian). Wird auf dem Audio-Thread aufgerufen.
    var onCapturedAudio: (@Sendable (Data) -> Void)?
    /// Alle geplanten Audioblöcke sind abgespielt. Wird auf einem Hintergrund-Thread aufgerufen.
    var onPlaybackDrained: (@Sendable () -> Void)?

    private static let logger = Logger(subsystem: "de.lumi.app", category: "RealtimeAudio")

    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let voicePitch = AVAudioUnitTimePitch()
    private let playbackFormat: AVAudioFormat
    private let transportFormat: AVAudioFormat

    private let lock = NSLock()
    private var converter: AVAudioConverter?
    private var isRunning = false
    private var isCaptureEnabled = false
    private var pendingBuffers = 0
    private var playbackGeneration = 0
    private var playedFramesInItem: AVAudioFramePosition = 0
    private var configurationObserver: NSObjectProtocol?

    init() {
        guard
            let playback = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Self.sampleRate, channels: 1, interleaved: false),
            let transport = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Self.sampleRate, channels: 1, interleaved: true)
        else {
            preconditionFailure("Standard-PCM-Formate müssen immer verfügbar sein")
        }
        playbackFormat = playback
        transportFormat = transport
        voicePitch.pitch = Self.voicePitchCents
        voicePitch.rate = 1
        engine.attach(playerNode)
        engine.attach(voicePitch)
    }

    deinit {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
        }
    }

    // MARK: - Start & Stopp

    func start() throws {
        lock.lock()
        let alreadyRunning = isRunning
        lock.unlock()
        guard !alreadyRunning else { return }

        try engine.inputNode.setVoiceProcessingEnabled(true)
        engine.connect(playerNode, to: voicePitch, format: playbackFormat)
        engine.connect(voicePitch, to: engine.mainMixerNode, format: playbackFormat)
        try installMicrophoneTap()

        engine.prepare()
        try engine.start()
        playerNode.play()

        lock.lock()
        isRunning = true
        lock.unlock()

        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: nil
        ) { [weak self] _ in
            self?.restartAfterConfigurationChange()
        }
    }

    func stop() {
        lock.lock()
        let wasRunning = isRunning
        isRunning = false
        isCaptureEnabled = false
        pendingBuffers = 0
        playbackGeneration += 1
        lock.unlock()
        guard wasRunning else { return }

        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
            self.configurationObserver = nil
        }
        engine.inputNode.removeTap(onBus: 0)
        playerNode.stop()
        engine.stop()
        do {
            try engine.inputNode.setVoiceProcessingEnabled(false)
        } catch {
            Self.logger.error("Voice Processing konnte nicht abgeschaltet werden: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Mikrofon-Daten erst weiterreichen, wenn die Verbindung steht.
    func setCaptureEnabled(_ enabled: Bool) {
        lock.lock()
        isCaptureEnabled = enabled
        lock.unlock()
    }

    // MARK: - Wiedergabe

    var hasPendingPlayback: Bool {
        lock.lock()
        defer { lock.unlock() }
        return pendingBuffers > 0
    }

    /// Neuer Sprach-Abschnitt von Lumi: Zähler für die abgespielte Dauer zurücksetzen.
    func beginNewItem() {
        lock.lock()
        playedFramesInItem = 0
        lock.unlock()
    }

    /// Plant PCM16-Daten (24 kHz, mono) zur Wiedergabe ein.
    func enqueuePlayback(_ pcm16: Data) {
        let frameCount = pcm16.count / MemoryLayout<Int16>.size
        guard
            frameCount > 0,
            let buffer = AVAudioPCMBuffer(pcmFormat: playbackFormat, frameCapacity: AVAudioFrameCount(frameCount)),
            let channel = buffer.floatChannelData?[0]
        else { return }

        buffer.frameLength = AVAudioFrameCount(frameCount)
        pcm16.withUnsafeBytes { raw in
            for index in 0..<frameCount {
                let sample = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: index * 2, as: Int16.self))
                channel[index] = Float(sample) / 32_768
            }
        }

        lock.lock()
        guard isRunning else {
            lock.unlock()
            return
        }
        pendingBuffers += 1
        let generation = playbackGeneration
        lock.unlock()

        let frames = AVAudioFramePosition(frameCount)
        playerNode.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            self?.bufferFinished(generation: generation, frames: frames)
        }
        if !playerNode.isPlaying {
            playerNode.play()
        }
    }

    /// Barge-In: stoppt Lumis Stimme sofort und verwirft alle geplanten Blöcke.
    /// - Returns: abgespielte Millisekunden des aktuellen Abschnitts (für `conversation.item.truncate`).
    @discardableResult
    func interruptPlayback() -> Int {
        lock.lock()
        playbackGeneration += 1
        pendingBuffers = 0
        let playedMilliseconds = Int(Double(playedFramesInItem) / Self.sampleRate * 1_000)
        let running = isRunning
        lock.unlock()

        guard running else { return playedMilliseconds }
        playerNode.stop()
        // Reste der Stimme im Tonhöhen-Effekt verwerfen, damit nichts nachklingt.
        voicePitch.reset()
        playerNode.play()
        return playedMilliseconds
    }

    private func bufferFinished(generation: Int, frames: AVAudioFramePosition) {
        lock.lock()
        guard generation == playbackGeneration else {
            lock.unlock()
            return
        }
        pendingBuffers = max(0, pendingBuffers - 1)
        playedFramesInItem += frames
        let drained = pendingBuffers == 0
        lock.unlock()

        if drained {
            onPlaybackDrained?()
        }
    }

    // MARK: - Mikrofon

    private func installMicrophoneTap() throws {
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw PipelineError.microphoneUnavailable
        }
        guard let newConverter = AVAudioConverter(from: inputFormat, to: transportFormat) else {
            throw PipelineError.converterUnavailable
        }
        lock.lock()
        converter = newConverter
        lock.unlock()

        // ca. 100 ms pro Block
        let bufferSize = AVAudioFrameCount(inputFormat.sampleRate / 10)
        input.installTap(onBus: 0, bufferSize: bufferSize, format: inputFormat) { [weak self] buffer, _ in
            self?.handleCapturedBuffer(buffer)
        }
    }

    private func handleCapturedBuffer(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        let enabled = isCaptureEnabled
        let activeConverter = converter
        lock.unlock()
        guard enabled, let activeConverter, buffer.frameLength > 0 else { return }

        let ratio = transportFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: transportFormat, frameCapacity: capacity) else { return }

        var didProvideInput = false
        var conversionError: NSError?
        _ = activeConverter.convert(to: output, error: &conversionError) { _, status in
            if didProvideInput {
                status.pointee = .noDataNow
                return nil
            }
            didProvideInput = true
            status.pointee = .haveData
            return buffer
        }

        guard conversionError == nil, output.frameLength > 0, let samples = output.int16ChannelData?[0] else { return }
        let data = Data(bytes: samples, count: Int(output.frameLength) * MemoryLayout<Int16>.size)
        onCapturedAudio?(data)
    }

    /// Kopfhörer, Bluetooth oder Telefonat ändern die Audio-Route: Engine neu aufsetzen.
    private func restartAfterConfigurationChange() {
        lock.lock()
        let running = isRunning
        lock.unlock()
        guard running else { return }

        engine.inputNode.removeTap(onBus: 0)
        do {
            try installMicrophoneTap()
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
            }
            playerNode.play()
        } catch {
            Self.logger.error("Audio-Engine konnte nach Routenwechsel nicht neu starten: \(error.localizedDescription, privacy: .public)")
        }
    }
}
