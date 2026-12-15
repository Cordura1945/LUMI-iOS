import Foundation

/// Lumis Gesichtsausdrücke in der Rive-Datei (`mood` im View Model „LumiVM“).
/// Der `rawValue` ist der Schlüssel des Enum-Werts in `lumi_eule.riv`.
enum LumiPuppetMood: String, CaseIterable, Sendable {
    case ruhig
    case froh
    case lachen
    case traurig
    case muede
    case wach
    case neugierig
    case ueberrascht
    case nachdenklich
    case schuechtern
}

/// Einmal-Signale der Rive-Datei (Trigger im View Model „LumiVM“).
enum LumiPuppetTrigger: String, CaseIterable, Sendable {
    /// Aufwachen: Augen gehen auf, die Laterne beginnt zu leuchten
    case wake
    /// Einschlafen: Laterne erlischt, Augen fallen zu
    case sleep
    /// Kleiner Freudenhüpfer mit Flügelschlag
    case cheer
    /// Lumi fliegt kurz hoch und landet wieder
    case fly
    /// Kleine Pirouette auf der Stelle
    case spin
}

/// Alles, was Lumis animierte Figur von außen braucht. Die Rive-Figur und Test-Attrappen erfüllen es.
@MainActor
protocol LumiPuppetControlling: AnyObject {
    func fire(_ trigger: LumiPuppetTrigger)
    func setListening(_ isListening: Bool)
    func setSpeaking(_ isSpeaking: Bool)
    func setMood(_ mood: LumiPuppetMood)
}

/// Übersetzt Lumis bisherige Video-Befehle (Clips und Schleifen) in Signale für die Rive-Figur.
/// So bleibt der Gesprächsablauf unverändert, und die Figur folgt ihm.
@MainActor
final class LumiPuppetDirector {
    weak var puppet: LumiPuppetControlling?

    /// Nach so vielen Sekunden kehrt ein kurzer Gesichtsausdruck (z. B. Lachen) zu „ruhig“ zurück.
    static let moodHoldSeconds: TimeInterval = 6

    private(set) var currentMood: LumiPuppetMood = .ruhig
    private var moodResetTask: Task<Void, Never>?

    init(puppet: LumiPuppetControlling? = nil) {
        self.puppet = puppet
    }

    /// Lumi wacht auf (Antippen des Schlaf-Screens).
    func wakeUp() {
        setMood(.wach, hold: false)
        puppet?.fire(.wake)
    }

    /// Eine Dauerschleife beginnt: zuhören, sprechen oder ruhig dasitzen.
    func loop(_ clip: LumiClip) {
        switch clip {
        case .listening:
            puppet?.setSpeaking(false)
            puppet?.setListening(true)
        case .speaking:
            puppet?.setListening(false)
            puppet?.setSpeaking(true)
        case .idleLoop:
            puppet?.setListening(false)
            puppet?.setSpeaking(false)
        case .introLanding, .wakeUp, .helloWave, .thinking, .happy, .comfort, .fallAsleep:
            break
        }
    }

    /// Ein Einmal-Clip war gewünscht: Die Figur zeigt die passende Reaktion.
    func react(_ clip: LumiClip) {
        switch clip {
        case .wakeUp:
            wakeUp()
        case .introLanding, .helloWave:
            setMood(.froh, hold: false)
            puppet?.fire(.cheer)
        case .happy:
            setMood(.lachen, hold: false)
            puppet?.fire(.cheer)
        case .thinking:
            setMood(.nachdenklich, hold: false)
        case .comfort:
            setMood(.traurig, hold: false)
        case .fallAsleep:
            puppet?.setListening(false)
            puppet?.setSpeaking(false)
            setMood(.muede, hold: true)
            puppet?.fire(.sleep)
        case .idleLoop, .listening, .speaking:
            loop(clip)
        }
    }

    /// Bewegung auf Zuruf der Gesprächs-KI. Gibt `false` zurück, wenn keine Rive-Figur da ist.
    @discardableResult
    func perform(_ move: LumiMove) -> Bool {
        guard let puppet else { return false }
        switch move {
        case .drehen:
            puppet.fire(.spin)
        case .fliegen, .fluegel_schlagen:
            puppet.fire(.fly)
        case .huepfen:
            setMood(.froh, hold: false)
            puppet.fire(.cheer)
        }
        return true
    }

    /// Gesichtsausdruck auf Zuruf der Gesprächs-KI. Kehrt nach `moodHoldSeconds` zu „ruhig“ zurück.
    @discardableResult
    func show(_ face: LumiPuppetMood) -> Bool {
        guard puppet != nil else { return false }
        setMood(face, hold: face == .muede)
        return true
    }

    /// Setzt einen Gesichtsausdruck. Kurze Ausdrücke kehren nach `moodHoldSeconds` zu „ruhig“ zurück.
    func setMood(_ mood: LumiPuppetMood, hold: Bool) {
        moodResetTask?.cancel()
        moodResetTask = nil
        currentMood = mood
        puppet?.setMood(mood)
        guard !hold, mood != .ruhig else { return }
        moodResetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.moodHoldSeconds))
            guard !Task.isCancelled, let self, self.currentMood == mood else { return }
            self.currentMood = .ruhig
            self.puppet?.setMood(.ruhig)
        }
    }
}
