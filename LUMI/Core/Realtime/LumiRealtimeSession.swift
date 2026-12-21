import Foundation

/// Zustandsmeldungen einer Live-Verbindung an die Oberfläche.
enum RealtimeUpdate: Equatable {
    case connected
    case lumiStartedSpeaking
    case lumiFinishedSpeaking
    case childStartedSpeaking
    case childStoppedSpeaking
    case lumiText(String)
    case failed(RealtimeFailure)
}

enum RealtimeFailure: Error, Equatable {
    case notConfigured
    case tokenUnavailable
    case localSpeechUnavailable
    case microphoneUnavailable
    case connectionLost

    var childMessage: String {
        switch self {
        case .notConfigured, .tokenUnavailable, .connectionLost:
            "Lumi ist gerade ganz weit weg und kann dich nicht hören. Versuch es gleich noch einmal."
        case .localSpeechUnavailable:
            "Lumi kann gerade nicht offline zuhören. Bitte frag einen Erwachsenen. Geschichten kannst du trotzdem hören."
        case .microphoneUnavailable:
            "Lumi kann dich gerade nicht hören. Bitte frag Mama oder Papa."
        }
    }
}

/// Eine Live-Verbindung mit Lumi: echt (Realtime-Modell) oder Demo (offline, für Tests und Screenshots).
@MainActor
protocol LumiRealtimeSession: AnyObject {
    /// Zustandsmeldungen, immer auf dem Main-Thread.
    var onUpdate: ((RealtimeUpdate) -> Void)? { get set }
    /// Führt ein geprüftes Bildschirm-Signal aus und liefert die Rückmeldung an das Modell.
    var toolHandler: ((LumiToolCall) -> String)? { get set }
    /// Lautstärke von Lumis Stimme (0…1), etwa 30-mal pro Sekunde, solange die Verbindung steht. Main-Thread.
    var onVoiceLevel: ((Double) -> Void)? { get set }

    func start() async throws
    /// Text im Namen des Kindes (z. B. für Tests und die Offline-Demo; das Kind selbst spricht nur).
    func sendChildText(_ text: String)
    /// Unsichtbarer Hinweis an Lumi (z. B. „Zeit ist fast um“).
    func sendSystemNote(_ text: String)
    /// Stiller Hinweis für die KI (z. B. eine Berührung), ohne dass sie sofort antwortet.
    func sendContext(_ text: String)
    /// Lumis Stimme sofort stoppen.
    func interruptLumi()
    func stop()
}
