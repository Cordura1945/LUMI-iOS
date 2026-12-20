import XCTest
@testable import LUMI

/// Merkt sich alle Signale, die bei der Figur ankommen.
@MainActor
private final class RecordingPuppet: LumiPuppetControlling {
    enum Signal: Equatable {
        case trigger(LumiPuppetTrigger)
        case listening(Bool)
        case speaking(Bool)
        case mood(LumiPuppetMood)
    }

    var signals: [Signal] = []

    func fire(_ trigger: LumiPuppetTrigger) { signals.append(.trigger(trigger)) }
    func setListening(_ isListening: Bool) { signals.append(.listening(isListening)) }
    func setSpeaking(_ isSpeaking: Bool) { signals.append(.speaking(isSpeaking)) }
    func setMood(_ mood: LumiPuppetMood) { signals.append(.mood(mood)) }

    var triggers: [LumiPuppetTrigger] {
        signals.compactMap { if case .trigger(let trigger) = $0 { return trigger } else { return nil } }
    }

    var lastMood: LumiPuppetMood? {
        signals.reversed().compactMap { if case .mood(let mood) = $0 { return mood } else { return nil } }.first
    }
}

/// Figur mit den Fähigkeiten der 3D-Lumi (Bewegungsfolgen, Befehle, Gefühle, Stimme, Licht).
@MainActor
private final class RecordingFigure: LumiPuppetControlling {
    var triggers: [LumiPuppetTrigger] = []
    var moods: [LumiPuppetMood] = []
    var played: [[LumiStep]] = []
    var commands: [String] = []
    var feelings: [LumiEmotion] = []
    var voiceLevels: [Double] = []
    var lighting: [LumiLighting] = []
    var blends: [[LumiEmotion: Double]] = []
    var looks: [String] = []
    var lanterns: [Double] = []

    func fire(_ trigger: LumiPuppetTrigger) { triggers.append(trigger) }
    func setListening(_ isListening: Bool) {}
    func setSpeaking(_ isSpeaking: Bool) {}
    func setMood(_ mood: LumiPuppetMood) { moods.append(mood) }
    func play(_ steps: [LumiStep]) -> Bool { played.append(steps); return true }
    func follow(command: String) -> Bool { commands.append(command); return true }
    func express(_ emotion: LumiEmotion, strength: Double) -> Bool { feelings.append(emotion); return true }
    func setVoiceLevel(_ level: Double) { voiceLevels.append(level) }
    func setLighting(_ lighting: LumiLighting) { self.lighting.append(lighting) }
    func blend(_ mix: [LumiEmotion: Double]) -> Bool { blends.append(mix); return true }
    func look(x: Double, y: Double) { looks.append("\(x),\(y)") }
    func setLanternLevel(_ level: Double) { lanterns.append(level) }
}

@MainActor
final class LumiPuppetDirectorTests: XCTestCase {
    private var puppet: RecordingPuppet!
    private var director: LumiPuppetDirector!

    override func setUp() async throws {
        puppet = RecordingPuppet()
        director = LumiPuppetDirector(puppet: puppet)
    }

    func testWakeUpFiresWakeTrigger() {
        director.react(.wakeUp)
        XCTAssertEqual(puppet.triggers, [.wake])
        XCTAssertEqual(puppet.lastMood, .wach)
    }

    func testListeningAndSpeakingLoopsAreExclusive() {
        director.loop(.listening)
        XCTAssertEqual(puppet.signals, [.speaking(false), .listening(true)])

        puppet.signals.removeAll()
        director.loop(.speaking)
        XCTAssertEqual(puppet.signals, [.listening(false), .speaking(true)])

        puppet.signals.removeAll()
        director.loop(.idleLoop)
        XCTAssertEqual(puppet.signals, [.listening(false), .speaking(false)])
    }

    func testMovesFireTheMatchingTriggers() {
        XCTAssertTrue(director.perform(.drehen))
        XCTAssertTrue(director.perform(.fliegen))
        XCTAssertTrue(director.perform(.fluegel_schlagen))
        XCTAssertTrue(director.perform(.huepfen))
        XCTAssertEqual(puppet.triggers, [.spin, .fly, .fly, .cheer])
        XCTAssertEqual(puppet.lastMood, .froh)
    }

    func testFaceIsShownOnThePuppet() {
        XCTAssertTrue(director.show(.ueberrascht))
        XCTAssertEqual(puppet.lastMood, .ueberrascht)
    }

    func testWithoutPuppetMovesReportFallback() {
        let lonely = LumiPuppetDirector()
        XCTAssertFalse(lonely.perform(.drehen))
        XCTAssertFalse(lonely.show(.lachen))
    }

    func testHappyLaughsAndCheers() {
        director.react(.happy)
        XCTAssertEqual(puppet.lastMood, .lachen)
        XCTAssertEqual(puppet.triggers, [.cheer])
    }

    func testThinkingAndComfortOnlyChangeTheFace() {
        director.react(.thinking)
        XCTAssertEqual(puppet.lastMood, .nachdenklich)
        director.react(.comfort)
        XCTAssertEqual(puppet.lastMood, .traurig)
        XCTAssertTrue(puppet.triggers.isEmpty)
    }

    func testFallAsleepStopsTalkingAndSleeps() {
        director.loop(.speaking)
        puppet.signals.removeAll()
        director.react(.fallAsleep)
        XCTAssertEqual(puppet.signals, [.listening(false), .speaking(false), .mood(.muede), .trigger(.sleep)])
    }

    func testShortMoodReturnsToCalm() async throws {
        director.react(.thinking)
        XCTAssertEqual(director.currentMood, .nachdenklich)
        try await Task.sleep(for: .seconds(LumiPuppetDirector.moodHoldSeconds + 0.5))
        XCTAssertEqual(director.currentMood, .ruhig)
        XCTAssertEqual(puppet.lastMood, .ruhig)
    }

    func testHeldMoodStays() async throws {
        director.react(.fallAsleep)
        try await Task.sleep(for: .seconds(LumiPuppetDirector.moodHoldSeconds + 0.5))
        XCTAssertEqual(director.currentMood, .muede)
    }

    func testMoodKeysMatchRiveEnum() {
        // Die Schlüssel müssen exakt den Enum-Werten in lumi_eule.riv entsprechen.
        XCTAssertEqual(
            LumiPuppetMood.allCases.map(\.rawValue),
            ["ruhig", "froh", "lachen", "traurig", "muede", "wach", "neugierig", "ueberrascht", "nachdenklich", "schuechtern"]
        )
        XCTAssertEqual(LumiPuppetTrigger.allCases.map(\.rawValue), ["wake", "sleep", "cheer", "fly", "spin"])
    }

    func testSpeechEnvelopeStaysInRangeAndBreathes() {
        var envelope = SpeechEnvelope()
        var values: [Double] = []
        for _ in 0..<300 {
            values.append(envelope.next(step: 1.0 / 30.0))
        }
        XCTAssertTrue(values.allSatisfy { (0...100).contains($0) })
        XCTAssertGreaterThan(values.max() ?? 0, 40, "Der Schnabel muss sich sichtbar öffnen")
        XCTAssertTrue(values.contains(0), "Zwischen den Silben schließt sich der Schnabel")
    }

    // MARK: - 3D-Figur

    func testFigurePlaysEveryMoveAsSteps() {
        let figure = RecordingFigure()
        let director = LumiPuppetDirector(puppet: figure)
        XCTAssertTrue(director.perform(.rundflug))
        XCTAssertTrue(director.perform(.winken))
        XCTAssertEqual(figure.played, [[.spin, .up, .left, .right, .center, .land], [.wave]])
        XCTAssertTrue(figure.triggers.isEmpty, "Die 3D-Figur braucht keine Rive-Signale")
    }

    func testFigureFollowsCommandsAndFeelings() {
        let figure = RecordingFigure()
        let director = LumiPuppetDirector(puppet: figure)
        XCTAssertTrue(director.perform(command: "hüpf zweimal nach links"))
        XCTAssertTrue(director.feel(.staunen, strength: 0.9))
        director.voice(0.4)
        director.light(.day)
        XCTAssertEqual(figure.commands, ["hüpf zweimal nach links"])
        XCTAssertEqual(figure.feelings, [.staunen])
        XCTAssertEqual(director.currentEmotion, .staunen)
        XCTAssertEqual(figure.voiceLevels, [0.4])
        XCTAssertEqual(figure.lighting, [.day])
    }

    /// „Niemand wollte mit mir spielen“: hinschauen, mitfühlend, näher hüpfen, sanft leuchten, lauschen.
    func testCompassionBehaviorRunsTheWholeSequence() {
        let figure = RecordingFigure()
        let director = LumiPuppetDirector(puppet: figure)
        var dimming: [Double] = []
        director.onRoomDimming = { dimming.append($0) }
        XCTAssertTrue(director.behave(.mitgefuehl))
        XCTAssertEqual(figure.looks, ["0.0,0.35"])
        XCTAssertEqual(figure.blends, [[.traurig: 0.45, .lieb: 0.55]])
        XCTAssertEqual(figure.lanterns, [0.55])
        XCTAssertEqual(figure.played, [[.hopCenter, .listen]])
        XCTAssertEqual(director.currentBehavior, .mitgefuehl)
        XCTAssertEqual(director.currentEmotion, .lieb)
        XCTAssertEqual(dimming, [0], "Das Zimmer wird wieder hell")

        XCTAssertTrue(director.behave(.mitmuede))
        XCTAssertEqual(dimming.last, 0.35, "Bei Müdigkeit wird das Zimmer gedimmt")
    }

    func testMixedFeelingsAndTouches() {
        let figure = RecordingFigure()
        let director = LumiPuppetDirector(puppet: figure)
        var touches: [LumiTouchZone] = []
        director.onTouch = { touches.append($0) }
        XCTAssertTrue(director.feel(mix: [.staunen: 0.6, .froh: 0.4]))
        XCTAssertEqual(figure.blends, [[.staunen: 0.6, .froh: 0.4]])
        XCTAssertEqual(director.currentEmotion, .staunen)
        director.touched(.belly)
        XCTAssertEqual(touches, [.belly])
        XCTAssertNotNil(LumiTouchZone.belly.contextNote)
        XCTAssertNil(LumiTouchZone.air.contextNote)
    }

    func testRivePuppetShowsBehaviorAsFace() {
        XCTAssertTrue(director.behave(.kichern))
        XCTAssertEqual(puppet.lastMood, .lachen)
        XCTAssertTrue(director.feel(mix: [.traurig: 0.7, .lieb: 0.3]))
        XCTAssertEqual(puppet.lastMood, .traurig)
    }

    func testFigureComfortsWithItsOwnMove() {
        let figure = RecordingFigure()
        LumiPuppetDirector(puppet: figure).react(.comfort)
        XCTAssertEqual(figure.played, [[.comfort]])
        XCTAssertTrue(figure.moods.isEmpty)
    }

    func testRivePuppetFallsBackToTriggersAndFaces() {
        XCTAssertTrue(director.perform(.winken))
        XCTAssertFalse(director.perform(.nicken), "Nicken kann die Rive-Figur nicht, dann zeigt die App das Video")
        XCTAssertTrue(director.perform(command: "dreh dich"))
        XCTAssertTrue(director.feel(.traurig, strength: 0.6))
        XCTAssertEqual(puppet.triggers, [.cheer, .cheer])
        XCTAssertEqual(puppet.lastMood, .traurig)
    }

    func testEngineWithoutLumiHtmlFallsBack() {
        let engine = LumiVideoEngine()
        engine.attach(figure: Lumi3DFigure(bundle: Bundle(for: Self.self))) {
            LumiRivePuppet(bundle: Bundle(for: Self.self))
        }
        XCTAssertNil(engine.puppet, "Ohne Lumi.html und ohne .riv bleibt die Bühne beim Video")
        XCTAssertNil(engine.figure3D)
    }

    func testAppBundleContainsLumi3D() {
        let appBundle = Bundle(for: LumiVideoEngine.self)
        XCTAssertTrue(Lumi3DFigure(bundle: appBundle).isAvailable, "Lumi.html muss im App-Bundle liegen")
        let engine = LumiVideoEngine()
        engine.attach(figure: Lumi3DFigure(bundle: appBundle))
        XCTAssertNotNil(engine.figure3D)
    }

    func testEngineWithoutRiveFileKeepsVideo() {
        let engine = LumiVideoEngine()
        engine.attach(puppet: LumiRivePuppet(bundle: Bundle(for: Self.self)))
        XCTAssertNil(engine.puppet, "Ohne .riv-Datei bleibt die Bühne beim Video")
    }
}
