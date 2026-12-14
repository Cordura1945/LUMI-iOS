import AVFoundation
import OSLog

/// Verwaltet die AVAudioSession.
/// - Außerhalb des Gesprächs: ruhige Wiedergabe (`.ambient`), respektiert den Stummschalter.
/// - Im Live-Gespräch: `.playAndRecord` mit `.voiceChat` (Echo-Unterdrückung, Lautsprecher).
enum AudioSessionManager {
    private static let logger = Logger(subsystem: "de.lumi.app", category: "AudioSession")

    enum MicrophoneAccess: Equatable {
        case granted
        case denied
        case undetermined
    }

    /// Wiedergabe, die den Stummschalter respektiert und andere Audio-Apps nicht unterbricht.
    static func configureForAmbientPlayback() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            logger.error("Audio-Session konnte nicht konfiguriert werden: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Sprach-Session für das Live-Gespräch: Mikrofon + Lautsprecher mit Echo-Unterdrückung.
    static func configureForConversation() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .voiceChat,
            options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
        )
        try session.setPreferredSampleRate(24_000)
        try session.setPreferredIOBufferDuration(0.02)
        try session.setActive(true)
    }

    /// Beendet die Sprach-Session und kehrt zur ruhigen Wiedergabe zurück.
    static func endConversation() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setActive(false, options: [.notifyOthersOnDeactivation])
        } catch {
            logger.error("Sprach-Session konnte nicht beendet werden: \(error.localizedDescription, privacy: .public)")
        }
        configureForAmbientPlayback()
    }

    static var microphoneAccess: MicrophoneAccess {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .granted
        case .denied: .denied
        case .undetermined: .undetermined
        @unknown default: .denied
        }
    }

    /// Fragt die Mikrofon-Erlaubnis an (nur beim ersten Mal erscheint der System-Dialog).
    static func requestMicrophoneAccess() async -> Bool {
        switch microphoneAccess {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            return await AVAudioApplication.requestRecordPermission()
        }
    }
}
