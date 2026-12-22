import AVFoundation
import OSLog

/// Verwaltet die AVAudioSession.
/// - Außerhalb des Gesprächs: ruhige Wiedergabe (`.ambient`), respektiert den Stummschalter.
/// - Im Live-Gespräch: übernimmt das ElevenLabs-SDK (WebRTC mit Echo-Unterdrückung); danach zurück zu `.ambient`.
/// - Bei Nest-Geschichten: `.playback`, damit die Geschichte auch bei Stummschalter und gesperrtem Bildschirm weiterläuft.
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

    @MainActor private static var currentClaim = 0

    /// Übernimmt den Ton für ein Gespräch oder eine Geschichte. Wer danach noch aufräumt, stört nicht mehr.
    @MainActor static func claim() -> Int {
        currentClaim += 1
        return currentClaim
    }

    /// Wie `endConversation()`, aber nur, wenn der Ton seitdem nicht übernommen wurde.
    @MainActor static func endConversation(claim: Int) {
        guard claim == currentClaim else { return }
        endConversation()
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

    /// Wiedergabe für Nest-Geschichten: läuft trotz Stummschalter und im Hintergrund (UIBackgroundModes: audio).
    static func configureForStoryPlayback() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [])
            try session.setActive(true)
        } catch {
            logger.error("Geschichten-Wiedergabe konnte nicht vorbereitet werden: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Beendet die Geschichten-Wiedergabe und kehrt zur ruhigen Wiedergabe zurück.
    static func endStoryPlayback() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setActive(false, options: [.notifyOthersOnDeactivation])
        } catch {
            logger.error("Geschichten-Wiedergabe konnte nicht beendet werden: \(error.localizedDescription, privacy: .public)")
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
