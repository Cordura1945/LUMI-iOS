import AVFoundation
import XCTest
@testable import LUMI

@MainActor
final class LumiOpeningTests: XCTestCase {
    func testFilmsAndMelodyAreInTheApp() async throws {
        for daytime in [true, false] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: LumiOpening.filmName(daytime: daytime), withExtension: "mp4"))
            let duration = try await AVURLAsset(url: url).load(.duration).seconds
            XCTAssertEqual(duration, LumiOpening.filmSeconds, accuracy: 0.1)
        }
        XCTAssertNotNil(Bundle.main.url(forResource: LumiOpening.musicName, withExtension: "m4a"))
    }

    func testTapSkipsTheFilmOnce() throws {
        let opening = try XCTUnwrap(LumiOpening(daytime: false, reduceMotion: false))
        opening.reveal()
        XCTAssertEqual(opening.phase, .playing, "Erst der Film, dann das Baumhaus")
        opening.skip()
        XCTAssertEqual(opening.phase, .waiting)
        opening.reveal()
        opening.skip()
        XCTAssertEqual(opening.phase, .revealing)
    }

    func testReduceMotionKeepsTheQuietStart() {
        XCTAssertNil(LumiOpening(daytime: true, reduceMotion: true))
    }
}
