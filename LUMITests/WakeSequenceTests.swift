import AVFoundation
import XCTest
@testable import LUMI

final class WakeSequenceTests: XCTestCase {
    func testStandardTimelineRunsStepsInOrder() {
        let cues = WakeTimeline.standard.cues
        XCTAssertEqual(cues.map(\.step), [.glowing, .blooming, .revealing])
        for (previous, next) in zip(cues, cues.dropFirst()) {
            XCTAssertLessThan(previous.start, next.start)
            XCTAssertLessThan(previous.step, next.step)
        }
        XCTAssertEqual(cues.first?.start, 0, "Die Laterne muss sofort beim Antippen reagieren")
    }

    func testLightSettlesBeforeLumiOpensHerEyes() {
        // Das Licht muss sich gelegt haben, bevor Lumi im Video die Augen öffnet.
        XCTAssertLessThan(WakeTimeline.standard.settledAt, WakeTimeline.eyesClosedHoldInClip)
        // Ruhig, aber nicht zäh: Kinder warten höchstens ca. 4 Sekunden auf die offenen Augen.
        XCTAssertLessThanOrEqual(WakeTimeline.eyesClosedHoldInClip, 4)
    }

    func testStepAtTime() {
        let timeline = WakeTimeline.standard
        XCTAssertEqual(timeline.step(at: -1), .sleeping)
        XCTAssertEqual(timeline.step(at: 0), .glowing)
        XCTAssertEqual(timeline.step(at: 2), .blooming)
        XCTAssertEqual(timeline.step(at: 10), .revealing)
    }

    func testReducedMotionIsSingleCrossfade() {
        let timeline = WakeTimeline.forReducedMotion(true)
        XCTAssertEqual(timeline.cues.count, 1)
        XCTAssertEqual(timeline.cues.first?.step, .awake)
        XCTAssertEqual(WakeTimeline.forReducedMotion(false), .standard)
    }

    func testPaintingIsCoveredByLightWhenSwappingToVideo() {
        // Das Schlafbild verschwindet genau in der Phase, in der das Laternenlicht Lumi einhüllt.
        XCTAssertEqual(WakeStep.glowing.paintingOpacity, 1)
        XCTAssertEqual(WakeStep.blooming.paintingOpacity, 0)
        XCTAssertEqual(WakeStep.blooming.videoOpacity, 1)
        XCTAssertEqual(WakeStep.blooming.bloom, 1)
        XCTAssertEqual(WakeStep.revealing.bloom, 0)
    }

    func testSkyBrightensAndStaysBright() {
        XCTAssertEqual(WakeStep.sleeping.dawn, 0)
        XCTAssertEqual(WakeStep.glowing.dawn, 0)
        for step in [WakeStep.blooming, .revealing, .awake] {
            XCTAssertEqual(step.dawn, 1, "\(step)")
            XCTAssertLessThan(step.starVisibility, 1, "\(step)")
        }
        XCTAssertEqual(WakeStep.sleeping.sleepTextOpacity, 1)
        XCTAssertEqual(WakeStep.glowing.sleepTextOpacity, 0)
    }

    func testDebugNamesCoverAllSteps() {
        let names = ["sleeping", "glowing", "blooming", "revealing", "awake"]
        XCTAssertEqual(names.compactMap(WakeStep.init(debugName:)), WakeStep.allCases)
        XCTAssertNil(WakeStep(debugName: "unbekannt"))
    }

    func testWakeUpClipIsSilentOneShot() {
        XCTAssertFalse(LumiClip.wakeUp.isLoop)
        XCTAssertFalse(LumiClip.wakeUp.playsOwnAudio)
    }

    func testWakeUpClipIsBundledAndHoldsClosedEyes() async throws {
        let url = try XCTUnwrap(LumiClip.wakeUp.url(), "wake_up.mp4 fehlt im App-Bundle")
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        // Standbild mit geschlossenen Augen + ca. 2,3 s Augen öffnen
        XCTAssertGreaterThan(duration, WakeTimeline.eyesClosedHoldInClip + 1.5)
        XCTAssertLessThan(duration, WakeTimeline.eyesClosedHoldInClip + 3)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertTrue(audioTracks.isEmpty, "Das Aufwachen bleibt lautlos")
    }

    @MainActor
    func testWakeUpStartsWithWakeClipThenIntro() async throws {
        let engine = LumiVideoEngine()
        engine.wakeUp()
        XCTAssertEqual(engine.phase, .preparing)
        try await waitForPhase(engine) { $0 == .oneShot(.wakeUp) }

        // Antippen während des Aufwachens springt direkt zu Lumis Vorstellung, nicht ins Menü.
        engine.skipOneShot()
        try await waitForPhase(engine) { $0 == .oneShot(.introLanding) }
        XCTAssertFalse(engine.hasFinishedOneShot)

        engine.skipOneShot()
        try await waitForPhase(engine) { $0 == .looping(.idleLoop) }
        XCTAssertTrue(engine.hasFinishedOneShot)
    }

    @MainActor
    func testSkipWhilePreparingOnlyDropsWakeClip() async throws {
        let engine = LumiVideoEngine()
        engine.wakeUp()
        engine.skipOneShot()
        try await waitForPhase(engine) { $0 == .oneShot(.introLanding) }
    }

    @MainActor
    func testLaterWakeUpSkipsIntro() async throws {
        let engine = LumiVideoEngine()
        engine.loop(.idleLoop)
        try await waitForPhase(engine) { $0 == .looping(.idleLoop) }

        // Nach einer Gute-Nacht-Geschichte: nur Augen öffnen, keine zweite Vorstellung.
        engine.wakeUp()
        try await waitForPhase(engine) { $0 == .oneShot(.wakeUp) }
        engine.skipOneShot()
        try await waitForPhase(engine) { $0 == .looping(.idleLoop) }
    }

    @MainActor
    private func waitForPhase(
        _ engine: LumiVideoEngine,
        timeout: TimeInterval = 5,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ matches: (LumiVideoEngine.Phase) -> Bool
    ) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !matches(engine.phase) {
            if Date() > deadline {
                XCTFail("Phase nicht erreicht, aktuell: \(engine.phase)", file: file, line: line)
                return
            }
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}
