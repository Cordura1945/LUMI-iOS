import Foundation

/// Zustandsmeldungen einer Live-Verbindung an die Oberfläche.
enum RealtimeUpdate: Equatable {
    case connected
    case lumiStartedSpeaking
    case lumiFinishedSpeaking
    case childStartedSpeaking
    case childStoppedSpeaking
    /// Lumi überlegt: Das Mikrofon ist zu, die Antwort entsteht gerade.
    case lumiThinking
    /// Mikrofon wirklich offen oder zu
    case microphone(Bool)
    /// Woher die gerade begonnene Antwort kommt (Vergleich)
    case answered(AnswerSource)
    case lumiText(String)
    case failed(RealtimeFailure)
}

enum RealtimeFailure: Error, Equatable {
    case notConfigured
    case tokenUnavailable
    case localSpeechUnavailable
    case localModelMissing
    case localModelFailed
    case microphoneUnavailable
    case connectionLost

    var childMessage: String {
        switch self {
        case .notConfigured, .tokenUnavailable, .connectionLost:
            "Lumi ist gerade ganz weit weg und kann dich nicht hören. Versuch es gleich noch einmal."
        case .localSpeechUnavailable:
            "Lumi kann gerade nicht offline zuhören. Bitte frag einen Erwachsenen. Geschichten kannst du trotzdem hören."
        case .localModelMissing, .localModelFailed:
            "Lumi kann gerade nicht frei erzählen. Bitte frag einen Erwachsenen. Tippen und Geschichten gehen trotzdem."
        case .microphoneUnavailable:
            "Lumi kann dich gerade nicht hören. Bitte frag Mama oder Papa."
        }
    }
}

/// Hinweis der App an Lumi. Die Online-KI liest `text`; die Offline-Lumi richtet sich nach `kind`,
/// damit sie keine Sätze deuten muss.
struct LumiNote: Equatable {
    enum Kind: Equatable {
        case arrival(LumiPlace)
        case world(LumiWorldEvent)
        case touch(LumiTouchZone)
        /// Etwas im Zimmer oder Spiel: genau diesen Satz (offline als Aufnahme)
        case say(String)
        case farewell
    }

    let text: String
    let kind: Kind
}

/// Eine Live-Verbindung mit Lumi: online, auf dem Gerät oder als Demo (für Tests und Screenshots).
@MainActor
protocol LumiRealtimeSession: AnyObject {
    /// Zustandsmeldungen, immer auf dem Main-Thread.
    var onUpdate: ((RealtimeUpdate) -> Void)? { get set }
    /// Führt ein geprüftes Bildschirm-Signal aus und liefert die Rückmeldung an das Modell.
    var toolHandler: ((LumiToolCall) -> String)? { get set }
    /// Lautstärke von Lumis Stimme (0…1), etwa 30-mal pro Sekunde, solange die Verbindung steht. Main-Thread.
    var onVoiceLevel: ((Double) -> Void)? { get set }
    /// So lange war das Kind schon still, wenn `.childStoppedSpeaking` kommt (zählt zur Antwortzeit).
    var endOfSpeechDelay: TimeInterval { get }

    func start() async throws
    /// Text im Namen des Kindes (Antippen, Vergleichssätze, Tests).
    func sendChildText(_ text: String)
    /// Unsichtbarer Hinweis an Lumi, auf den sie antwortet (z. B. „Zeit ist fast um“).
    func sendSystemNote(_ note: LumiNote)
    /// Stiller Hinweis (z. B. eine Berührung), ohne dass sie sofort antwortet.
    func sendContext(_ note: LumiNote)
    /// Lumis Stimme sofort stoppen.
    func interruptLumi()
    func stop()
}

extension LumiRealtimeSession {
    var endOfSpeechDelay: TimeInterval { 0 }
}
