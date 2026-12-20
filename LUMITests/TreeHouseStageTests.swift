import XCTest
@testable import LUMI

final class TreeHouseStageTests: XCTestCase {
    /// Lumis Füße stehen genau auf der gewünschten Höhe, und die WebView reicht bis nach oben.
    func testLumiStandsOnTheCarpet() {
        for screen in [CGSize(width: 390, height: 844), CGSize(width: 375, height: 667), CGSize(width: 430, height: 932), CGSize(width: 820, height: 1180)] {
            let ground = TreeHouse.groundY(in: screen)
            let frame = Lumi3DStageLayout.frame(in: screen, groundY: ground)
            let feet = frame.minY + Lumi3DStageLayout.ground(in: frame.size)
            XCTAssertEqual(feet, ground, accuracy: 0.5, "\(screen)")
            XCTAssertEqual(frame.midX, screen.width / 2, accuracy: 0.5)
            XCTAssertLessThanOrEqual(frame.minY, 30, "Platz zum Hochfliegen \(screen)")
            XCTAssertLessThanOrEqual(frame.width, 520)
        }
    }

    /// Das Standbild „Lumi schläft“ steht mittig auf dem Teppich, genau wie die geladene 3D-Figur.
    func testSleepingPictureStandsWhereTheFigureStands() {
        let screen = CGSize(width: 390, height: 844)
        let frame = Lumi3DStageLayout.frame(in: screen, groundY: TreeHouse.groundY(in: screen))
        let picture = Lumi3DStageLayout.sleepingPictureFrame(for: frame)
        let ground = frame.minY + Lumi3DStageLayout.ground(in: frame.size)
        XCTAssertEqual(picture.midX, screen.width / 2, accuracy: 1)
        XCTAssertEqual(picture.maxY, ground + 0.0388 * frame.width, accuracy: 1, "Füße mit Schatten auf der Bodenlinie")
        XCTAssertEqual(picture.width / picture.height, 713.0 / 839.0, accuracy: 0.01, "Seitenverhältnis des Bildes")
    }

    func testCarpetSitsAtTheGivenShareOfTheBackdrop() {
        // iPhone mit dem Seitenverhältnis der Kulisse: genau 64 %
        let screen = CGSize(width: 1170 / 3, height: 2535 / 3)
        XCTAssertEqual(TreeHouse.groundY(in: screen), screen.height * 0.64, accuracy: 0.5)
        // Breiterer Bildschirm: Die Kulisse wird oben und unten angeschnitten, der Teppich wandert mit
        let wide = CGSize(width: 375, height: 667)
        XCTAssertLessThan(TreeHouse.groundY(in: wide), wide.height * 0.7)
        XCTAssertGreaterThan(TreeHouse.groundY(in: wide), wide.height * 0.6)
    }

    func testDaytimeAndLighting() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 8))!
        let night = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 21))!
        XCTAssertTrue(TreeHouse.isDaytime(at: morning, calendar: calendar))
        XCTAssertFalse(TreeHouse.isDaytime(at: night, calendar: calendar))

        XCTAssertEqual(TreeHouse.lighting(for: .sleeping, daytime: true), .asleep)
        XCTAssertEqual(TreeHouse.lighting(for: .glowing, daytime: true), LumiLighting(night: true, lantern: true))
        XCTAssertEqual(TreeHouse.lighting(for: .awake, daytime: true), .day)
        XCTAssertEqual(TreeHouse.lighting(for: .awake, daytime: false), .awakeAtNight)
        XCTAssertEqual(TreeHouse.nightAmount(for: .sleeping, daytime: true), 1)
        XCTAssertEqual(TreeHouse.nightAmount(for: .awake, daytime: true), 0)
        XCTAssertEqual(TreeHouse.nightAmount(for: .awake, daytime: false), 1)
    }
}
