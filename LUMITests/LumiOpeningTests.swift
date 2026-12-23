import AVFoundation
import XCTest
@testable import LUMI

@MainActor
final class LumiOpeningTests: XCTestCase {
    private func opening(introduces: Bool = false, childName: String? = "Mia") throws -> LumiOpening {
        try XCTUnwrap(LumiOpening(daytime: false, introduces: introduces, childName: childName, reduceMotion: false))
    }

    private func freshDefaults() throws -> UserDefaults {
        let name = "LumiOpeningTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testFilmsAndMelodiesAreInTheApp() async throws {
        for introduces in [true, false] {
            for (daytime, season) in [(true, LumiSeason.winter), (false, .winter), (true, .weihnachten), (false, .weihnachten)] {
                let name = LumiOpening.filmName(daytime: daytime, introduces: introduces, season: season)
                let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "mp4"), name)
                let duration = try await AVURLAsset(url: url).load(.duration).seconds
                XCTAssertEqual(duration, LumiOpening.filmSeconds(introduces: introduces), accuracy: 0.1)
            }
            XCTAssertNotNil(Bundle.main.url(forResource: LumiOpening.musicName(introduces: introduces), withExtension: "m4a"))
        }
    }

    func testTapSkipsTheFilmOnce() throws {
        let opening = try opening()
        opening.reveal()
        XCTAssertEqual(opening.phase, .playing, "Erst der Film, dann das Baumhaus")
        opening.skip()
        XCTAssertEqual(opening.phase, .waiting)
        XCTAssertTrue(opening.wasSkipped)
        opening.reveal()
        opening.skip()
        XCTAssertEqual(opening.phase, .revealing)
    }

    func testReduceMotionKeepsTheQuietStart() {
        XCTAssertNil(LumiOpening(daytime: true, introduces: false, childName: nil, reduceMotion: true))
    }

    func testLumiIntroducesHerselfOnceAndThenGreetsByName() throws {
        XCTAssertTrue(LumiOpening.filmSentence(introduces: true, childName: "Mia").contains("Ich heiße Lumi"))
        XCTAssertEqual(LumiOpening.filmSentence(introduces: false, childName: "Mia"), "Huhu, Mia!")

        let defaults = try freshDefaults()
        let first = LumiStartGreeting.sentencesAfterLanding(try opening(introduces: true), season: .winter, defaults: defaults)
        XCTAssertEqual(first.count, 4, "Hallo, Jahreszeit, Zuhause, Mütze")
        XCTAssertEqual(first.first, "Huhu, Mia!")
        XCTAssertTrue(defaults.bool(forKey: LumiStartGreeting.introducedKey))

        let facts = try (0..<4).flatMap { _ in LumiStartGreeting.sentencesAfterLanding(try opening(), season: .winter, defaults: defaults) }
        XCTAssertEqual(Set(facts).count, 4, "Jedes Mal etwas anderes")
        for sentence in first + facts + LumiScript.bundled.aboutLumi {
            XCTAssertNotNil(LumiScript.recording(for: sentence), sentence)
            XCTAssertFalse(sentence.hasSuffix("?"), "Lumi hört beim Start noch nicht zu: \(sentence)")
        }
    }

    func testAnImpatientChildIsOnlyGreeted() throws {
        let opening = try opening(introduces: true)
        opening.skip()
        let defaults = try freshDefaults()
        XCTAssertEqual(LumiStartGreeting.sentencesAfterLanding(opening, season: .winter, defaults: defaults), ["Huhu, Mia!"])
        XCTAssertFalse(defaults.bool(forKey: LumiStartGreeting.introducedKey), "Die Vorstellung kommt beim nächsten Start noch einmal")
    }
}
