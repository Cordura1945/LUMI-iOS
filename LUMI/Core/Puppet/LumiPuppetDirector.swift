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

/// Alles, was Lumis animierte Figur von außen braucht. 3D-Figur, Rive-Figur und Test-Attrappen erfüllen es.
/// Die Fähigkeiten der 3D-Figur (freie Bewegungsfolgen, Gefühle, Stimmpegel, Licht) haben Standard-
/// Umsetzungen, die „kann ich nicht“ melden; der Director fällt dann auf Signale und Gesichter zurück.
@MainActor
protocol LumiPuppetControlling: AnyObject {
    func fire(_ trigger: LumiPuppetTrigger)
    func setListening(_ isListening: Bool)
    func setSpeaking(_ isSpeaking: Bool)
    func setMood(_ mood: LumiPuppetMood)
    /// Spielt Bewegungen nacheinander. `false`, wenn die Figur das nicht kann.
    func play(_ steps: [LumiStep]) -> Bool
    /// Deutscher Bewegungsbefehl wie „hüpf zweimal nach links und dreh dich“. `false`, wenn die Figur das nicht kann.
    func follow(command: String) -> Bool
    /// Zeigt ein Gefühl und hält es beim Sprechen. `false`, wenn die Figur das nicht kann.
    func express(_ emotion: LumiEmotion, strength: Double) -> Bool
    /// Lautstärke von Lumis Stimme (0…1), etwa 30-mal pro Sekunde, solange sie spricht.
    func setVoiceLevel(_ level: Double)
    /// Licht im Baumhaus und Bauchlampe.
    func setLighting(_ lighting: LumiLighting)
    /// Mehrere Gefühle zugleich (0…1 je Gefühl). `false`, wenn die Figur das nicht kann.
    func blend(_ mix: [LumiEmotion: Double]) -> Bool
    /// Blickziel: x und y von -1 (links/unten) bis 1 (rechts/oben).
    func look(x: Double, y: Double)
    /// Bauchlampe stufenlos (0…1), unabhängig vom Licht der Szene.
    func setLanternLevel(_ level: Double)
}

extension LumiPuppetControlling {
    func play(_ steps: [LumiStep]) -> Bool { false }
    func follow(command: String) -> Bool { false }
    func express(_ emotion: LumiEmotion, strength: Double) -> Bool { false }
    func setVoiceLevel(_ level: Double) {}
    func setLighting(_ lighting: LumiLighting) {}
    func blend(_ mix: [LumiEmotion: Double]) -> Bool { false }
    func look(x: Double, y: Double) {}
    func setLanternLevel(_ level: Double) {}
}

/// Übersetzt Lumis bisherige Video-Befehle (Clips und Schleifen) in Signale für die Rive-Figur.
/// So bleibt der Gesprächsablauf unverändert, und die Figur folgt ihm.
@MainActor
final class LumiPuppetDirector {
    weak var puppet: LumiPuppetControlling?

    /// Nach so vielen Sekunden kehrt ein kurzer Gesichtsausdruck (z. B. Lachen) zu „ruhig“ zurück.
    static let moodHoldSeconds: TimeInterval = 6
    /// So lange hält die 3D-Figur ein Gefühl beim Sprechen, dann wird sie wieder ruhig.
    static let emotionHoldSeconds: TimeInterval = 14

    private(set) var currentMood: LumiPuppetMood = .ruhig
    private var moodResetTask: Task<Void, Never>?
    private var emotionResetTask: Task<Void, Never>?
    private(set) var currentEmotion: LumiEmotion = .ruhig
    /// Zuletzt gezeigtes Verhalten (für Tests und Rückmeldungen)
    private(set) var currentBehavior: LumiBehavior?
    /// Licht der Szene, auf das Lumi nach einem Verhalten zurückkehrt
    private(set) var sceneLighting: LumiLighting?
    /// Zimmer abdunkeln (0 … 0,45); die Bühne legt dann einen dunklen Schleier über die Kulisse.
    var onRoomDimming: ((Double) -> Void)?
    /// Berührung der Figur (für Haptik und die Gesprächs-KI)
    var onTouch: ((LumiTouchZone) -> Void)?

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
            // Die 3D-Figur tröstet mit einer eigenen Bewegung, die Rive-Figur schaut mitfühlend.
            if puppet?.play([.comfort]) != true {
                setMood(.traurig, hold: false)
            }
        case .fallAsleep:
            puppet?.setListening(false)
            puppet?.setSpeaking(false)
            setMood(.muede, hold: true)
            puppet?.fire(.sleep)
        case .idleLoop, .listening, .speaking:
            loop(clip)
        }
    }

    /// Bewegung auf Zuruf der Gesprächs-KI. Gibt `false` zurück, wenn keine Figur da ist oder die
    /// Figur diese Bewegung nicht zeigen kann (dann zeigt die App das Video).
    @discardableResult
    func perform(_ move: LumiMove) -> Bool {
        guard let puppet else { return false }
        if puppet.play(move.steps) {
            return true
        }
        guard let trigger = move.riveTrigger else { return false }
        if trigger == .cheer {
            setMood(.froh, hold: false)
        }
        puppet.fire(trigger)
        return true
    }

    /// Freier Bewegungsbefehl der Gesprächs-KI (nur 3D-Figur). Ohne 3D zeigt die Figur einen Freudenhüpfer.
    @discardableResult
    func perform(command: String) -> Bool {
        guard let puppet else { return false }
        if puppet.follow(command: command) {
            return true
        }
        setMood(.froh, hold: false)
        puppet.fire(.cheer)
        return true
    }

    /// Gefühl auf Zuruf der Gesprächs-KI. Die 3D-Figur hält es beim Sprechen und wird nach
    /// `emotionHoldSeconds` wieder ruhig; die Rive-Figur zeigt das passende Gesicht.
    @discardableResult
    func feel(_ emotion: LumiEmotion, strength: Double) -> Bool {
        guard let puppet else { return false }
        emotionResetTask?.cancel()
        emotionResetTask = nil
        guard puppet.express(emotion, strength: strength) else {
            setMood(emotion.puppetMood, hold: false)
            return true
        }
        currentEmotion = emotion
        guard emotion != .ruhig else { return true }
        scheduleRelax(after: Self.emotionHoldSeconds, emotion: emotion)
        return true
    }

    /// Gesichtsausdruck auf Zuruf der Gesprächs-KI. Kehrt nach `moodHoldSeconds` zu „ruhig“ zurück.
    @discardableResult
    func show(_ face: LumiPuppetMood) -> Bool {
        guard puppet != nil else { return false }
        setMood(face, hold: face == .muede)
        return true
    }

    /// Lautstärke von Lumis echter Stimme (0…1): Der Schnabel der 3D-Figur folgt ihr.
    func voice(_ level: Double) {
        puppet?.setVoiceLevel(level)
    }

    /// Licht im Baumhaus (Tag/Nacht, Bauchlampe).
    func light(_ lighting: LumiLighting) {
        sceneLighting = lighting
        puppet?.setLighting(lighting)
    }

    /// Mehrere Gefühle zugleich, z. B. traurig 0,4 und lieb 0,6. Ohne 3D zeigt die Figur das stärkste.
    @discardableResult
    func feel(mix: [LumiEmotion: Double]) -> Bool {
        guard let puppet else { return false }
        let clean = mix.filter { $0.value > 0 && $0.key != .ruhig }
        guard let strongest = clean.max(by: { $0.value < $1.value })?.key else {
            return feel(.ruhig, strength: 1)
        }
        guard puppet.blend(clean) else {
            setMood(strongest.puppetMood, hold: false)
            return true
        }
        currentEmotion = strongest
        scheduleRelax(after: Self.emotionHoldSeconds, emotion: strongest)
        return true
    }

    /// Ganzer Verhaltensablauf (3D-Figur). Ohne 3D zeigt die Figur das passende Gesicht.
    @discardableResult
    func behave(_ behavior: LumiBehavior) -> Bool {
        guard let puppet else { return false }
        currentBehavior = behavior
        var played = false
        var shownEmotion: LumiEmotion?
        for step in behavior.steps {
            switch step {
            case .lookAtChild:
                puppet.look(x: 0, y: 0.35)
            case .lookUp:
                puppet.look(x: -0.25, y: 1)
            case .blend(let mix):
                if puppet.blend(mix) {
                    shownEmotion = mix.max(by: { $0.value < $1.value })?.key
                }
            case .relax:
                _ = puppet.express(.ruhig, strength: 1)
            case .lantern(let level):
                puppet.setLanternLevel(level)
            case .room(let level):
                onRoomDimming?(min(max(level, 0), 0.45))
            case .moves(let steps):
                played = puppet.play(steps) || played
            }
        }
        if !behavior.keepsRoomDimmed, !behavior.steps.contains(where: { if case .room = $0 { return true } else { return false } }) {
            onRoomDimming?(0)
        }
        guard played else {
            // Rive oder Video: wenigstens das passende Gesicht
            setMood(behavior.fallbackMood, hold: false)
            return true
        }
        currentEmotion = shownEmotion ?? .ruhig
        scheduleRelax(after: Self.emotionHoldSeconds, emotion: currentEmotion)
        return true
    }

    /// Berührung der 3D-Figur weiterreichen.
    func touched(_ zone: LumiTouchZone) {
        onTouch?(zone)
    }

    /// Nach einer Weile wieder ruhig werden und das Licht der Szene übernehmen.
    private func scheduleRelax(after seconds: TimeInterval, emotion: LumiEmotion) {
        emotionResetTask?.cancel()
        emotionResetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self, self.currentEmotion == emotion else { return }
            self.currentEmotion = .ruhig
            _ = self.puppet?.express(.ruhig, strength: 1)
            if let lighting = self.sceneLighting {
                self.puppet?.setLighting(lighting)
            }
        }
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
