import Foundation

/// Alle Videoclips von Lumi. Der `rawValue` ist der Dateiname im App-Bundle (ohne Endung).
/// Ein Clip wird ausgetauscht, indem man nur die Datei mit gleichem Namen ersetzt.
enum LumiClip: String, CaseIterable, Sendable {
    // Dauerschleifen
    case idleLoop = "idle_loop"
    case listening = "listening"
    case speaking = "speaking"

    // Einmal-Clips
    case introLanding = "intro_landing"
    /// Aufwachen: Augen zu (ruhiges Standbild), dann öffnet Lumi langsam die Augen.
    /// Rückwärts laufendes Ende von `intro_landing`, ohne Ton.
    case wakeUp = "wake_up"
    case helloWave = "hello_wave"
    case thinking = "thinking"
    case happy = "happy"
    case comfort = "comfort"
    case fallAsleep = "fall_asleep"

    /// Unterstützte Dateiendungen, in dieser Reihenfolge gesucht.
    static let supportedExtensions = ["mp4", "mov", "m4v"]

    var isLoop: Bool {
        switch self {
        case .idleLoop, .listening, .speaking: true
        case .introLanding, .wakeUp, .helloWave, .thinking, .happy, .comfort, .fallAsleep: false
        }
    }

    /// Nur das Intro spielt seine eigene Tonspur ab. Schleifen laufen stumm,
    /// damit später die Live-Stimme ungestört bleibt.
    var playsOwnAudio: Bool {
        self == .introLanding
    }

    /// Sucht die Datei im App-Bundle.
    func url(in bundle: Bundle = .main) -> URL? {
        for fileExtension in Self.supportedExtensions {
            if let url = bundle.url(forResource: rawValue, withExtension: fileExtension) {
                return url
            }
        }
        return nil
    }
}
