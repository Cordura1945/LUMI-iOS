import Observation
import OSLog
import SwiftUI
import WebKit

/// Lumi als 3D-Figur (Lumi V8): `Lumi.html` im App-Bundle enthält Modell, Bewegungssteuerung und Three.js.
/// Sie läuft in einer durchsichtigen `WKWebView`, offline, ohne Netzwerk und ohne Mikrofon.
///
/// Gesteuert wird über `window.Lumi` (siehe `tools/lumi3d/Einbindung.md`). Alle Werte gehen als Daten über
/// `callAsyncJavaScript(arguments:)` hinein, nie als zusammengesetzter Quelltext.
/// Ereignisse (`ready`, `action`, `idle`, `error`, `lost`) kommen über den Nachrichtenkanal `lumi` zurück.
@MainActor
@Observable
final class Lumi3DFigure: LumiPuppetControlling {
    static let resourceName = "Lumi"
    static let resourceExtension = "html"
    /// Ohne `ready` nach so vielen Sekunden gilt die 3D-Figur als nicht darstellbar (Rückfall auf Rive/Video).
    /// Großzügig: Bis dahin zeigt die Bühne den Startfilm oder das Schlafbild. Lieber kurz warten als die Ersatzfigur zeigen.
    static let readyTimeoutSeconds: TimeInterval = 45
    /// Beim Start schläft Lumi schneller ein und wird erst danach eingeblendet.
    static let fallAsleepSpeed = 1.6
    /// So lange wartet das Standbild höchstens auf das erste wirklich gezeichnete Bild der Figur.
    static let firstFrameTimeoutSeconds: TimeInterval = 25

    /// Funktionen von `window.Lumi`, die die App aufruft.
    enum Function: String {
        case run, hear, feel, setEmotion, blend, look, lookOutside, setVoice, lamp, night, shadow, interactive, speed, turnBy, stop, touch, hat
    }

    private static let logger = Logger(subsystem: "de.lumi.app", category: "Lumi3DFigure")

    /// `Lumi.html` liegt im Bundle.
    let isAvailable: Bool
    /// Erst sichtbar, wenn Lumi wirklich gezeichnet ist (und beim Start fertig eingeschlafen).
    /// Bis dahin steht das Standbild da, sonst wäre das Baumhaus kurz leer.
    private(set) var isShown = false
    /// WebGL fehlt oder das Modell ließ sich nicht darstellen.
    private(set) var hasFailed = false
    /// Helligkeit der Bauchlampe (0…1), für den Lichtschein auf Boden und Wänden
    private(set) var lanternLevel: Double = 0
    /// Ein Gespräch läuft: Dann bleiben Lumis eigene Gewohnheiten klein (kein Ausflug ans Fenster).
    @ObservationIgnored var isInConversation = false

    /// Wird aufgerufen, wenn die 3D-Figur nicht dargestellt werden kann.
    @ObservationIgnored var onFailure: (@MainActor () -> Void)?
    /// Das Kind hat Lumi berührt (Kopf, Bauch, Mütze, Boden, Fenster …).
    @ObservationIgnored var onTouch: (@MainActor (LumiTouchZone) -> Void)?
    @ObservationIgnored private let touchFeedback = UIImpactFeedbackGenerator(style: .soft)

    private let fileURL: URL?
    @ObservationIgnored private var webViewStorage: WKWebView?
    @ObservationIgnored private var bridge: Lumi3DBridge?
    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var pending: [(Function, [Any])] = []
    @ObservationIgnored private var readyTimeout: Task<Void, Never>?
    @ObservationIgnored private var revealTask: Task<Void, Never>?
    @ObservationIgnored private var startsAsleep: Bool
    @ObservationIgnored private(set) var isAsleep: Bool
    @ObservationIgnored private(set) var isSpeaking = false
    /// Eine Bewegung läuft (Flug, Hüpfer, Winken …). Plaudern und Lauschen unterbrechen sie nicht.
    @ObservationIgnored private(set) var isPerforming = false
    /// Auf einer Reise zwischen den Welten: Lumi bleibt in der Luft, plaudert nicht los und hat keine Gewohnheiten.
    @ObservationIgnored private(set) var isTraveling = false
    private var isBusy: Bool { isPerforming || isTraveling }
    @ObservationIgnored private(set) var lighting: LumiLighting
    /// Aktuelle Festmütze; wird auch nach einem Neuladen der Figur wieder aufgesetzt.
    @ObservationIgnored private var hat: String?
    /// Lumi darf berührt werden (nur wach im Baumhaus oder in einer Welt, nicht auf Reisen)
    private(set) var allowsTouches = false
    /// Zeitpunkt der letzten Bewegung, Stimme oder Berührung (für Lumis eigene Gewohnheiten)
    @ObservationIgnored private var lastActivity = Date.now
    @ObservationIgnored private var nextHabitDelay: TimeInterval = 16
    @ObservationIgnored private var habitTask: Task<Void, Never>?
    @ObservationIgnored private var yawnTask: Task<Void, Never>?

    init(bundle: Bundle = .main, startsAsleep: Bool = true) {
        let url = bundle.url(forResource: Self.resourceName, withExtension: Self.resourceExtension)
        fileURL = url
        isAvailable = url != nil
        self.startsAsleep = startsAsleep
        isAsleep = startsAsleep
        lighting = startsAsleep ? .asleep : .awakeAtNight
        if !isAvailable {
            Self.logger.info("Lumi.html fehlt im Bundle – Lumi bleibt bei Rive oder Video.")
        }
    }

    /// Legt die WebView schon beim App-Start an, damit Lumi geladen ist, bevor der Bildschirm erscheint.
    func prepare() {
        guard isAvailable, !hasFailed else { return }
        _ = webView
    }

    /// Die Ansicht der Figur. Wird beim ersten Zugriff angelegt und lädt `Lumi.html`.
    var webView: WKWebView {
        if let webViewStorage { return webViewStorage }
        let view = makeWebView()
        webViewStorage = view
        return view
    }

    /// Eigene Gesten der Figur (drehen, Kopf streicheln, Lampe antippen). Im Schlaf aus, damit der Tipp die App weckt.
    func setAllowsTouches(_ allowed: Bool) {
        guard allowed != allowsTouches else { return }
        allowsTouches = allowed
        call(.interactive, [allowed])
    }

    // MARK: - LumiPuppetControlling

    func fire(_ trigger: LumiPuppetTrigger) {
        if isTraveling, trigger != .sleep { return }
        switch trigger {
        case .wake:
            // Aufwachen und das Kind mit einem Winken begrüßen
            isAsleep = false
            run([.wake, .wave])
            startHabits()
        case .sleep:
            isAsleep = true
            if isTraveling {
                isTraveling = false
                call(.shadow, [true])
            }
            isSpeaking = false
            stopHabits()
            run([.sleep])
        case .cheer:
            run([.hop])
        case .fly:
            run([.fly, .up, .center, .land])
        case .spin:
            run([.spin])
        }
    }

    func setListening(_ isListening: Bool) {
        guard isListening, !isAsleep, !isSpeaking, !isBusy else { return }
        runAmbient(.listen)
    }

    func setSpeaking(_ isSpeaking: Bool) {
        guard isSpeaking != self.isSpeaking else { return }
        self.isSpeaking = isSpeaking
        if isSpeaking, !isAsleep, !isBusy {
            // Plaudern bewegt Kopf und Körper; den Schnabel steuert der echte Stimmpegel.
            // Läuft gerade eine Bewegung (z. B. ein Flug), plaudert Lumi erst nach der Landung.
            runAmbient(.speak)
        } else if !isSpeaking {
            call(.setVoice, [0])
        }
    }

    func setMood(_ mood: LumiPuppetMood) {
        guard !isAsleep else { return }
        switch mood {
        case .ruhig, .wach:
            call(.setEmotion, ["neutral", 1])
        case .froh:
            call(.feel, ["joy", 0.6])
        case .lachen:
            call(.feel, ["joy", 1])
        case .traurig:
            call(.feel, ["sad", 0.7])
        case .neugierig:
            call(.feel, ["wonder", 0.5])
        case .ueberrascht:
            call(.feel, ["wonder", 1])
        case .nachdenklich:
            if !isBusy { runAmbient(.listen) }
        case .schuechtern:
            call(.feel, ["love", 0.5])
        case .muede:
            if !isBusy { runAmbient(.blink) }
        }
    }

    func play(_ steps: [LumiStep]) -> Bool {
        guard isAvailable, !hasFailed, !steps.isEmpty else { return false }
        // Auf der Reise fliegt Lumi schon; andere Bewegungen würden sie mitten im Flug landen lassen.
        guard !isTraveling || steps.contains(.sleep) else { return true }
        if let last = steps.last(where: { $0 == .sleep || $0 == .wake }) {
            isAsleep = last == .sleep
        }
        run(steps)
        return true
    }

    func follow(command: String) -> Bool {
        guard isAvailable, !hasFailed else { return false }
        guard !isTraveling else { return true }
        if isAsleep {
            isAsleep = false
            run([.wake])
        }
        // Bis `action`/`idle` zurückkommen, gilt der Befehl als laufende Bewegung.
        isPerforming = true
        call(.hear, [command]) { [weak self] understood in
            // Nichts verstanden: Lumi bleibt frei zum Plaudern
            if understood as? Bool != true {
                self?.isPerforming = false
            }
        }
        return true
    }

    func express(_ emotion: LumiEmotion, strength: Double) -> Bool {
        guard isAvailable, !hasFailed else { return false }
        let level = min(max(strength, 0), 1)
        if emotion == .ruhig {
            call(.setEmotion, ["neutral", 1])
        } else {
            call(.feel, [emotion.scriptName, level])
            call(.setEmotion, [emotion.scriptName, level])
        }
        return true
    }

    func setVoiceLevel(_ level: Double) {
        // Pegel nur live weitergeben, nie aufstauen
        guard isReady, !hasFailed, !isAsleep, level.isFinite else { return }
        call(.setVoice, [min(max(level, 0), 1)])
    }

    func setLighting(_ lighting: LumiLighting) {
        self.lighting = lighting
        applyLighting()
    }

    func blend(_ mix: [LumiEmotion: Double]) -> Bool {
        guard isAvailable, !hasFailed else { return false }
        var map: [String: Double] = [:]
        for (emotion, value) in mix where emotion != .ruhig && value > 0 {
            map[emotion.scriptName] = min(max(value, 0), 1)
        }
        if map.isEmpty {
            call(.setEmotion, ["neutral", 1])
        } else {
            call(.blend, [map])
        }
        return true
    }

    func look(x: Double, y: Double) {
        guard x.isFinite, y.isFinite else { return }
        call(.look, [min(max(x, -1), 1), min(max(y, -1), 1)])
    }

    func setLanternLevel(_ level: Double) {
        guard level.isFinite else { return }
        lanternLevel = min(max(level, 0), 1)
        call(.lamp, [lanternLevel])
    }

    /// Lumi folgt einem Punkt auf dem Bildschirm mit den Augen (z. B. dem Schmetterling).
    func watch(_ point: CGPoint?, screen: CGSize, groundFraction: CGFloat = TreeHouse.groundFraction) {
        guard let point, !isAsleep, !isTraveling, screen.width > 0 else { return }
        let frame = Lumi3DStageLayout.frame(in: screen, groundY: TreeHouse.groundY(in: screen, fraction: groundFraction))
        look(x: (point.x - frame.midX) / (frame.width / 2), y: (frame.midY - point.y) / (frame.height / 2))
    }

    // MARK: - Berührungen

    enum TouchPhase: String {
        case down, move, up, cancel
    }

    /// Finger auf Lumis Bühne, in Punkten der WebView (oben links = 0, 0).
    func touch(_ phase: TouchPhase, at point: CGPoint) {
        guard allowsTouches || phase == .cancel, point.x.isFinite, point.y.isFinite else { return }
        call(.touch, [phase.rawValue, Double(point.x), Double(point.y)])
    }

    // MARK: - Reisen zwischen den Welten

    /// Lumi hebt ab und schwebt für eine Reise (bis `endTravel`). Wartet, bis der Start fertig ist.
    func takeOff() async {
        guard isAvailable, !hasFailed, !isAsleep else { return }
        isTraveling = true
        // Laufende Gewohnheit (z. B. aus dem Fenster schauen) abbrechen, dann abheben
        call(.stop, [])
        // Der Bodenschatten würde sonst mitfliegen und im Zimmer schweben.
        call(.shadow, [false])
        run([.fly])
        let start = Date.now
        try? await Task.sleep(for: .milliseconds(300))
        while isPerforming, Date.now.timeIntervalSince(start) < Self.takeOffSeconds {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Längstens so lange wird auf den Start gewartet.
    static let takeOffSeconds: TimeInterval = 2.5

    /// Festmütze (`weihnacht`, `silvester`, `fasching`, `fruehling`), `nil`: die blaue
    func wear(hat: String?) {
        self.hat = hat
        if isReady { call(.hat, [hat ?? ""]) }
    }

    /// Dreht Lumi in der Luft (π: Rücken zum Kind, z. B. beim Wegfliegen).
    func turn(by radians: Double) {
        guard radians.isFinite else { return }
        call(.turnBy, [radians])
    }

    /// Reise zu Ende: landen und wieder frei für Gespräch und Gewohnheiten.
    func endTravel() {
        guard isTraveling else { return }
        isTraveling = false
        lastActivity = .now
        call(.shadow, [true])
        if !isAsleep {
            run([.land])
        }
    }

    // MARK: - Eigene Gewohnheiten

    /// Was Lumi von selbst tut, wenn eine Weile nichts passiert.
    enum Habit: CaseIterable {
        case lookAround, preen, stretch, hop, yawn, window
    }

    /// Wählt eine Gewohnheit nach Tageszeit und Lage. Abends gähnt sie öfter, im Gespräch bleibt es klein.
    static func habit(hour: Int, inConversation: Bool, roll: Double) -> Habit {
        let evening = hour >= 18 || hour < 7
        var options: [(Habit, Double)] = [(.lookAround, 4), (.preen, 2), (.stretch, 1.5), (.hop, 1)]
        options.append((.yawn, evening ? 3 : 0.4))
        if !inConversation {
            options.append((.window, 1.5))
        }
        let total = options.reduce(0) { $0 + $1.1 }
        var pick = min(max(roll, 0), 0.999_999) * total
        for (habit, weight) in options {
            if pick < weight { return habit }
            pick -= weight
        }
        return .lookAround
    }

    private func startHabits() {
        lastActivity = .now
        guard habitTask == nil else { return }
        habitTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                self.habitTick()
            }
        }
    }

    private func stopHabits() {
        habitTask?.cancel()
        habitTask = nil
        yawnTask?.cancel()
        yawnTask = nil
    }

    private func habitTick(now: Date = .now) {
        guard isReady, isShown, !isAsleep, !isSpeaking, !isBusy else { return }
        guard now.timeIntervalSince(lastActivity) >= nextHabitDelay else { return }
        let hour = Calendar.current.component(.hour, from: now)
        perform(Self.habit(hour: hour, inConversation: isInConversation, roll: Double.random(in: 0..<1)))
        lastActivity = now
        nextHabitDelay = isInConversation ? .random(in: 12...22) : .random(in: 9...18)
    }

    private func perform(_ habit: Habit) {
        switch habit {
        case .lookAround:
            look(x: .random(in: -0.85...0.85), y: .random(in: -0.15...0.6))
        case .preen:
            // Kopf zum Flügel drehen und kurz die Federn schütteln
            look(x: Bool.random() ? 0.75 : -0.75, y: -0.55)
            run([.flap])
        case .stretch:
            run([.flap])
        case .hop:
            run([.hop])
        case .yawn:
            yawn()
        case .window:
            call(.lookOutside, [])
        }
    }

    /// Gähnen: Kopf hoch, Schnabel weit auf und langsam wieder zu, dann blinzeln.
    private func yawn() {
        yawnTask?.cancel()
        look(x: 0, y: 1)
        _ = blend([.traurig: 0.2])
        yawnTask = Task { [weak self] in
            for step in 0...18 {
                let open = sin(Double(step) / 18 * .pi)
                self?.call(.setVoice, [open])
                try? await Task.sleep(for: .milliseconds(90))
                if Task.isCancelled { return }
            }
            guard let self else { return }
            _ = self.express(.ruhig, strength: 1)
            self.runAmbient(.blink)
            self.look(x: 0, y: 0.35)
        }
    }

    // MARK: - Ereignisse aus Lumi.html

    fileprivate func receive(_ body: Any) {
        guard let event = body as? [String: Any], let type = event["type"] as? String else { return }
        switch type {
        case "ready":
            becomeReady()
        case "action":
            let active = event["active"] as? String ?? ""
            isPerforming = !Self.ambientActions.contains(active)
        case "touch":
            guard let raw = event["zone"] as? String, let zone = LumiTouchZone(rawValue: raw) else { return }
            lastActivity = .now
            if zone != .air {
                touchFeedback.impactOccurred(intensity: zone == .belly ? 1 : 0.6)
            }
            onTouch?(zone)
        case "idle":
            // Zwischen zwei Schritten einer Folge ist Lumi noch beschäftigt.
            guard event["busy"] as? Bool != true else { return }
            isPerforming = false
            if isTraveling {
                // Auf der Reise schwebt Lumi weiter, bis sie ankommt.
            } else if event["airborne"] as? Bool == true, !isAsleep {
                // Nie in der Luft hängen bleiben
                run([.land])
            } else if isSpeaking, !isAsleep {
                // Spricht Lumi noch, plaudert sie weiter.
                runAmbient(.speak)
            }
        case "error":
            fail("Lumi.html meldet einen Fehler: \(event["message"] as? String ?? "ohne Angabe")")
        case "lost":
            // WebGL-Kontext verloren (z. B. Speicherdruck). Lumi.html meldet sich nach der Wiederherstellung mit `ready`.
            isReady = false
            isShown = false
        default:
            break
        }
    }

    fileprivate func webContentProcessDidTerminate() {
        Self.logger.notice("WebGL-Prozess beendet – Lumi wird neu geladen.")
        isReady = false
        isShown = false
        startsAsleep = isAsleep
        loadPage()
    }

    fileprivate func fail(_ reason: String) {
        guard !hasFailed else { return }
        Self.logger.error("\(reason, privacy: .public)")
        hasFailed = true
        isShown = false
        readyTimeout?.cancel()
        pending.removeAll()
        onFailure?()
    }

    // MARK: - Intern

    private func becomeReady() {
        readyTimeout?.cancel()
        readyTimeout = nil
        isReady = true
        call(.shadow, [true])
        call(.interactive, [allowsTouches])
        if let hat { call(.hat, [hat]) }
        applyLighting()
        isPerforming = false
        if startsAsleep, isAsleep {
            // Beim App-Start schnell einschlafen und erst dann zeigen
            startsAsleep = false
            call(.speed, [Self.fallAsleepSpeed])
            run([.sleep])
            revealTask?.cancel()
            revealTask = Task { [weak self] in
                await self?.showOnceDrawn(asleep: true)
                self?.call(.speed, [1])
            }
        } else {
            startsAsleep = false
            if isAsleep {
                run([.sleep])
            }
            revealTask?.cancel()
            let isAsleep = isAsleep
            revealTask = Task { [weak self] in await self?.showOnceDrawn(asleep: isAsleep) }
        }
        let queued = pending
        pending.removeAll()
        for (function, arguments) in queued {
            call(function, arguments)
        }
    }

    /// `ready` heißt nur, dass das Modell geladen ist. Das erste Bild dauert länger, weil die Grafikprogramme erst
    /// übersetzt werden. Hier wird gewartet, bis mehrere Bilder nachweislich fertig gezeichnet sind.
    /// Schlafend heißt: Die Augen sind ganz zu. Sonst blickt Lumi beim Überblenden kurz mit halb offenen Augen grimmig.
    private func showOnceDrawn(asleep: Bool) async {
        guard let webView = webViewStorage else { return }
        let hasDrawn = OnceFlag()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            webView.callAsyncJavaScript(Self.waitForFramesScript, arguments: ["asleep": asleep], in: nil, in: .page) { _ in
                if hasDrawn.set() { continuation.resume() }
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(Self.firstFrameTimeoutSeconds))
                if hasDrawn.set() { continuation.resume() }
            }
        }
        guard !Task.isCancelled, isReady, !hasFailed else { return }
        isShown = true
    }

    /// `readPixels` wartet, bis die Grafikkarte das Bild wirklich fertig hat.
    static let waitForFramesScript = """
        const canvas = document.querySelector('canvas');
        const gl = canvas && (canvas.getContext('webgl2') || canvas.getContext('webgl'));
        const pixel = new Uint8Array(4);
        const limit = performance.now() + 15000;
        for (let frame = 0; frame < 4; frame++) {
            await new Promise(resolve => requestAnimationFrame(resolve));
            if (gl) { gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, pixel); }
            const state = window.Lumi.status();
            if (asleep && !(state.asleep && !state.busy) && performance.now() < limit) { frame = 0; }
        }
        return true;
        """

    private func applyLighting() {
        lanternLevel = lighting.lantern ? 1 : 0
        call(.night, [lighting.night])
        call(.lamp, [lanternLevel])
    }

    /// Bewegungen, die eine laufende Bewegung nie unterbrechen.
    private static let ambientActions: Set<String> = ["", LumiStep.speak.rawValue, LumiStep.listen.rawValue, LumiStep.blink.rawValue]

    /// Bewegungsfolge: läuft bis zum Ende, Plaudern wartet so lange.
    private func run(_ steps: [LumiStep]) {
        isPerforming = true
        call(.run, [steps.map(\.rawValue)])
    }

    /// Plaudern, Lauschen, Blinzeln: nur, wenn gerade keine Bewegung läuft.
    private func runAmbient(_ step: LumiStep) {
        call(.run, [[step.rawValue]])
    }

    private func call(_ function: Function, _ arguments: [Any], then completion: (@MainActor (Any?) -> Void)? = nil) {
        guard isAvailable, !hasFailed else { return }
        if function != .setVoice || (arguments.first as? Double ?? 0) > 0.05 {
            lastActivity = .now
        }
        guard isReady, let webView = webViewStorage else {
            if function != .setVoice {
                pending.append((function, arguments))
            }
            return
        }
        let script = Self.callScript
        webView.callAsyncJavaScript(script, arguments: ["name": function.rawValue, "args": arguments], in: nil, in: .page) { result in
            switch result {
            case .success(let value):
                MainActor.assumeIsolated { completion?(value) }
            case .failure(let error):
                Self.logger.notice("Lumi.\(function.rawValue, privacy: .public) fehlgeschlagen: \(error.localizedDescription, privacy: .public)")
                MainActor.assumeIsolated { completion?(nil) }
            }
        }
    }

    /// Ruft `window.Lumi[name](...args)` auf. Liefert nur einfache Werte zurück (nie `undefined`),
    /// Ausnahmen in Lumi.html bleiben in der Seite.
    static let callScript = """
        const L = window.Lumi;
        if (!L || typeof L[name] !== 'function') { return false; }
        let result;
        try { result = L[name](...args); } catch (error) { return false; }
        if (result === undefined || result === null || typeof result === 'function') { return true; }
        if (typeof result === 'object') {
            try { return JSON.parse(JSON.stringify(result)); } catch (error) { return true; }
        }
        return result;
        """

    private func makeWebView() -> WKWebView {
        let bridge = Lumi3DBridge(figure: self)
        self.bridge = bridge

        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(bridge, name: "lumi")
        // Kein Lupen-/Kopiermenü und keine Textauswahl beim langen Drücken auf Lumi
        let noCallout = WKUserScript(
            source: "document.documentElement.style.webkitTouchCallout='none';document.documentElement.style.webkitUserSelect='none';",
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        configuration.userContentController.addUserScript(noCallout)
        configuration.allowsInlineMediaPlayback = true
        configuration.suppressesIncrementalRendering = true

        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.pinchGestureRecognizer?.isEnabled = false
        // Die WebView selbst nimmt keine Touches an: Ihre vielen eigenen Gesten-Erkenner zusammen mit den
        // SwiftUI-Gesten ließen UIKit abstürzen (Absturzbericht 0.12.0, `UIGestureGraphEdge`). Berührungen
        // kommen stattdessen über `touch(_:at:)` aus `Lumi3DStage` an.
        view.isUserInteractionEnabled = false
        view.navigationDelegate = bridge
        view.accessibilityElementsHidden = true
        #if DEBUG
        view.isInspectable = true
        #endif
        webViewStorage = view
        loadPage()
        return view
    }

    private func loadPage() {
        guard let fileURL, let webView = webViewStorage else { return }
        webView.loadFileURL(fileURL, allowingReadAccessTo: fileURL.deletingLastPathComponent())
        readyTimeout?.cancel()
        readyTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.readyTimeoutSeconds))
            guard !Task.isCancelled, let self, !self.isReady else { return }
            self.fail("Lumi.html wurde nicht rechtzeitig bereit.")
        }
    }
}

/// Nur der erste Aufruf von `set()` liefert `true`.
@MainActor
private final class OnceFlag {
    private var isSet = false

    func set() -> Bool {
        defer { isSet = true }
        return !isSet
    }
}

/// Nachrichtenkanal und Navigationsaufsicht der WebView. Hält die Figur nur schwach.
private final class Lumi3DBridge: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    weak var figure: Lumi3DFigure?

    init(figure: Lumi3DFigure) {
        self.figure = figure
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        let body = message.body
        MainActor.assumeIsolated {
            figure?.receive(body)
        }
    }

    /// Nur die eigene Datei im Bundle laden, keine Links ins Netz.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        navigationAction.request.url?.isFileURL == true ? .allow : .cancel
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        MainActor.assumeIsolated {
            figure?.webContentProcessDidTerminate()
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated {
            figure?.fail("Lumi.html konnte nicht geladen werden: \(error.localizedDescription)")
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated {
            figure?.fail("Lumi.html konnte nicht geladen werden: \(error.localizedDescription)")
        }
    }
}

/// Zeigt die 3D-Figur. Der Hintergrund bleibt durchsichtig, damit das Baumhaus dahinter sichtbar ist.
struct Lumi3DView: UIViewRepresentable {
    let figure: Lumi3DFigure

    func makeUIView(context: Context) -> WKWebView {
        figure.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// Lage der WebView, damit Lumis Füße auf einer bestimmten Bildschirmhöhe stehen.
///
/// `Lumi.html` V8 skaliert die Figur mit `base = min(h / 526, w / 456)` und stellt sie auf
/// `ground = min(0,934 · h, 0,49 · h + 209 · base)` (Pixel von oben). Daraus ergibt sich Rahmen und Höhe.
enum Lumi3DStageLayout {
    /// Lage des Standbilds „Lumi schläft“ (`Lumi3DSchlaf`, aus `Lumi.html` gerendert bei 312 × 810 pt):
    /// links, Breite, oberer Rand und Höhe als Anteil der WebView-Breite, oben relativ zur Bodenlinie.
    static let sleepingPicture = (x: CGFloat(0.1197), width: CGFloat(0.7618), top: CGFloat(-0.8576), height: CGFloat(0.8964))

    /// Rahmen des Standbilds im Bildschirm für einen WebView-Rahmen.
    static func sleepingPictureFrame(for frame: CGRect) -> CGRect {
        let ground = frame.minY + ground(in: frame.size)
        let picture = sleepingPicture
        return CGRect(
            x: frame.minX + picture.x * frame.width,
            y: ground + picture.top * frame.width,
            width: picture.width * frame.width,
            height: picture.height * frame.width
        )
    }

    /// Wo Lumi nach dem Abheben (`fly`) schwebt, gemessen in Lumi.html bei 312 × 810 pt:
    /// Mitte als Anteil der WebView-Breite (x von links, y über der Bodenlinie) und Breite mit Flügeln.
    static let hover = (x: CGFloat(0.497), aboveGround: CGFloat(0.936), width: CGFloat(0.56))

    /// Bildschirmpunkt der schwebenden Lumi für einen WebView-Rahmen.
    static func hoverCenter(for frame: CGRect) -> CGPoint {
        CGPoint(
            x: frame.minX + hover.x * frame.width,
            y: frame.minY + ground(in: frame.size) - hover.aboveGround * frame.width
        )
    }

    static let unitsWide: CGFloat = 456
    static let unitsHigh: CGFloat = 526
    static let feetUnits: CGFloat = 209
    static let groundShare: CGFloat = 0.49
    static let groundLimit: CGFloat = 0.934

    /// Bodenlinie der Figur innerhalb einer WebView dieser Größe.
    static func ground(in size: CGSize) -> CGFloat {
        let base = min(size.height / unitsHigh, size.width / unitsWide)
        return min(groundLimit * size.height, groundShare * size.height + feetUnits * base)
    }

    /// Rahmen der WebView im Bildschirm: Lumi steht mittig auf `groundY` und ist `width` breit skaliert.
    /// Die WebView reicht möglichst bis zum oberen Rand, damit Lumi nach oben fliegen kann.
    static func frame(in screen: CGSize, groundY: CGFloat, widthFraction: CGFloat = 0.8, maxWidth: CGFloat = 520) -> CGRect {
        let width = max(1, min(screen.width * widthFraction, maxWidth))
        let feet = feetUnits * width / unitsWide
        let minimumHeight = unitsHigh * width / unitsWide
        let height = min(max((groundY - feet) / groundShare, minimumHeight), max(screen.height, minimumHeight))
        let top = groundY - ground(in: CGSize(width: width, height: height))
        return CGRect(x: (screen.width - width) / 2, y: top, width: width, height: height)
    }
}
