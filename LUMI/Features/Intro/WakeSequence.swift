import Foundation

/// Ablauf des Aufwachens nach dem Antippen der schlafenden Lumi.
///
/// 1. `glowing`: Die Laterne in Lumis Bauch beginnt warm zu leuchten.
/// 2. `blooming`: Das Licht strömt aus der Laterne und hüllt Lumi ein, der Nachthimmel wird hell,
///    die Sterne verblassen. Unter dem Licht wird aus dem gemalten Schlafbild das Video (`wake_up`, Augen noch zu).
/// 3. `revealing`: Das Licht legt sich, Lumi steht frei im warmen Schein.
/// 4. `awake`: Im Video öffnet Lumi die Augen und stellt sich vor; danach erscheint das Menü.
enum WakeStep: Int, CaseIterable, Comparable, Sendable {
    case sleeping
    case glowing
    case blooming
    case revealing
    case awake

    static func < (lhs: WakeStep, rhs: WakeStep) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Debug-Name für `-LUMIWakeStep` (CI-Screenshots einzelner Phasen).
    init?(debugName: String) {
        switch debugName {
        case "sleeping": self = .sleeping
        case "glowing": self = .glowing
        case "blooming": self = .blooming
        case "revealing": self = .revealing
        case "awake": self = .awake
        default: return nil
        }
    }

    // MARK: - Darstellung je Phase (alle Werte 0…1)

    /// „Pssst … Lumi schläft.“ und der Hinweis darunter
    var sleepTextOpacity: Double { self == .sleeping ? 1 : 0 }

    /// Gemaltes Schlafbild
    var paintingOpacity: Double { self <= .glowing ? 1 : 0 }

    /// Leuchten der Laterne im Schlafbild
    var lanternGlow: Double {
        switch self {
        case .sleeping, .revealing, .awake: 0
        case .glowing, .blooming: 1
        }
    }

    /// Licht, das aus der Laterne strömt und Lumi kurz ganz einhüllt (verdeckt den Bildwechsel)
    var bloom: Double { self == .blooming ? 1 : 0 }

    /// Warmes Laternenlicht hinter Lumi (heller Hintergrund)
    var dawn: Double { self >= .blooming ? 1 : 0 }

    /// Sichtbarkeit der Sterne
    var starVisibility: Double { self >= .blooming ? 0.3 : 1 }

    /// Video-Bühne
    var videoOpacity: Double { self >= .blooming ? 1 : 0 }
}

/// Zeitplan der Aufwach-Sequenz. Rein rechnerisch, damit er ohne UI getestet werden kann.
struct WakeTimeline: Sendable, Equatable {
    struct Cue: Sendable, Equatable {
        /// Sekunden nach dem Antippen
        let start: TimeInterval
        let step: WakeStep
        /// Dauer der Überblendung in diesen Schritt
        let transition: TimeInterval
    }

    let cues: [Cue]

    /// So lange zeigt `wake_up.mp4` am Anfang Lumi mit geschlossenen Augen,
    /// bevor sie sie öffnet. Muss zur Videodatei passen (Standbild 3,6 s, danach ca. 2,3 s Augen öffnen).
    static let eyesClosedHoldInClip: TimeInterval = 3.6

    /// Ruhiger Standard-Ablauf, insgesamt ca. 3,4 s bis das Licht sich gelegt hat.
    static let standard = WakeTimeline(cues: [
        Cue(start: 0, step: .glowing, transition: 1.4),
        Cue(start: 1.5, step: .blooming, transition: 1.0),
        Cue(start: 2.6, step: .revealing, transition: 0.8)
    ])

    /// „Bewegung reduzieren“: nur eine einfache Überblendung.
    static let reducedMotion = WakeTimeline(cues: [
        Cue(start: 0, step: .awake, transition: 0.6)
    ])

    static func forReducedMotion(_ reduceMotion: Bool) -> WakeTimeline {
        reduceMotion ? .reducedMotion : .standard
    }

    /// Zeitpunkt, an dem alle Überblendungen abgeschlossen sind.
    var settledAt: TimeInterval {
        cues.map { $0.start + $0.transition }.max() ?? 0
    }

    /// Phase, die zum Zeitpunkt `time` nach dem Antippen erreicht ist.
    func step(at time: TimeInterval) -> WakeStep {
        cues.last { $0.start <= time }?.step ?? .sleeping
    }
}
