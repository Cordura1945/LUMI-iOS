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

    func testEngineWithoutRiveFileKeepsVideo() {
        let engine = LumiVideoEngine()
        engine.attach(puppet: LumiRivePuppet(bundle: Bundle(for: Self.self)))
        XCTAssertNil(engine.puppet, "Ohne .riv-Datei bleibt die Bühne beim Video")
    }
}
