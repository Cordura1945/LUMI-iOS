import AVFoundation
import OSLog

/// Verwaltet die AVAudioSession.
/// Modul 1 braucht nur ruhige Wiedergabe; das Realtime-Modul ergänzt später `.playAndRecord` mit `.voiceChat`.
enum AudioSessionManager {
    private static let logger = Logger(subsystem: "de.lumi.app", category: "AudioSession")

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
}
