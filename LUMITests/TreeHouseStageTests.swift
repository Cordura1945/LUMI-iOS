import XCTest
import UIKit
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

    func testWeatherFollowsTheSeason() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let winter = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9))!
        XCTAssertEqual(TreeHouseWeather.of(winter, calendar: calendar), .snow)
        XCTAssertFalse(TreeHouseWeather.snow.allowsButterfly)
        let autumnDays = (1...30).compactMap { calendar.date(from: DateComponents(year: 2026, month: 10, day: $0, hour: 9)) }
        let weathers = Set(autumnDays.map { TreeHouseWeather.of($0, calendar: calendar) })
        XCTAssertEqual(weathers, [.leaves, .rain], "Im Herbst wehen Blätter, an manchen Tagen regnet es")
    }

    func testWindowSitsInTheBackdrop() {
        let screen = CGSize(width: 1170 / 3, height: 2535 / 3)
        let center = TreeHouseWindow.screenPoint(TreeHouseWindow.center, in: screen)
        XCTAssertEqual(center.x, 592.0 / 3, accuracy: 0.5)
        XCTAssertLessThan(center.y, TreeHouse.groundY(in: screen), "Das Fenster liegt über dem Teppich")
    }

    @MainActor
    func testHabitsFitTimeAndSituation() {
        // Im Gespräch fliegt Lumi nie von selbst ans Fenster
        for roll in stride(from: 0.0, to: 1.0, by: 0.01) {
            XCTAssertNotEqual(Lumi3DFigure.habit(hour: 10, inConversation: true, roll: roll), .window)
        }
        let evening = (0..<100).map { Lumi3DFigure.habit(hour: 20, inConversation: true, roll: Double($0) / 100) }
        let morning = (0..<100).map { Lumi3DFigure.habit(hour: 10, inConversation: true, roll: Double($0) / 100) }
        XCTAssertGreaterThan(evening.filter { $0 == .yawn }.count, morning.filter { $0 == .yawn }.count, "Abends gähnt Lumi öfter")
        XCTAssertTrue((0..<100).map { Lumi3DFigure.habit(hour: 10, inConversation: false, roll: Double($0) / 100) }.contains(.window))
    }

    func testWorldsAreSortedUnderPlayAndLearn() {
        XCTAssertEqual(LumiPlace.places(in: .play), [.wolkenland, .geheimesBaumhaus])
        XCTAssertEqual(LumiPlace.places(in: .learn), [.fluesterwald, .maerchendorf])
        for place in LumiPlace.allCases {
            XCTAssertFalse(place.arrivalNote.isEmpty)
            XCTAssertNotNil(UIImage(named: place.imageName, in: Bundle(for: LumiVideoEngine.self), with: nil), "Kulisse \(place.imageName) fehlt")
            XCTAssertGreaterThan(place.groundFraction, 0.6)
            XCTAssertLessThan(place.groundFraction, 0.8)
        }
        XCTAssertEqual(LumiPlace(rawValue: "geheimes_baumhaus"), .geheimesBaumhaus)
    }

    func testWorldEventsBecomeHintsForLumi() {
        XCTAssertTrue(LumiWorldEvent.cloudCollected(3).note.contains("freudensprung"))
        XCTAssertTrue(LumiWorldEvent.fairyTale(["einen Schlüssel", "einen Frosch", "den Mond"]).note.contains("einen Schlüssel, einen Frosch, den Mond"))
        XCTAssertTrue(LumiWorldEvent.leafLifted(frog: true).note.contains("Frosch"))
    }

    func testFlightGoesThroughTheTreeHouseWindow() {
        let screen = CGSize(width: 390, height: 844)
        let frame = Lumi3DStageLayout.frame(in: screen, groundY: TreeHouse.groundY(in: screen))
        let hover = Lumi3DStageLayout.hoverCenter(for: frame)
        // Nach dem Abheben schwebt Lumi vor dem Fenster (gemessen in Lumi.html)
        XCTAssertEqual(hover.x, 194, accuracy: 3)
        XCTAssertEqual(hover.y, 248, accuracy: 6)

        let hoverWidth = Lumi3DStageLayout.hover.width * frame.width
        let window = LumiFlightPose.windowCircle(in: screen)
        let home = LumiFlightPose.home.placement(hoverCenter: hover, hoverWidth: hoverWidth, screen: screen)
        XCTAssertEqual(home.scale, 1)
        XCTAssertEqual(home.center, hover)

        let atWindow = LumiFlightPose.atWindow.placement(hoverCenter: hover, hoverWidth: hoverWidth, screen: screen)
        XCTAssertEqual(atWindow.center.x, window.midX, accuracy: 0.5)
        XCTAssertEqual(atWindow.center.y, window.midY, accuracy: 0.5)
        // Vor dem Fenster passt Lumi ganz in die Scheibe
        XCTAssertLessThan(hoverWidth * atWindow.scale, window.width * 0.7)

        let outside = LumiFlightPose.outside.placement(hoverCenter: hover, hoverWidth: hoverWidth, screen: screen)
        XCTAssertLessThan(outside.scale, atWindow.scale * 0.3)
        let distance = hypot(outside.center.x - window.midX, outside.center.y - window.midY)
        XCTAssertLessThan(distance, window.width / 2, "Draußen bleibt Lumi hinter der Scheibe sichtbar")

        for arriving in [true, false] {
            let sky = LumiFlightPose.farSky(arriving: arriving).placement(hoverCenter: hover, hoverWidth: hoverWidth, screen: screen)
            XCTAssertLessThan(sky.scale, 0.2)
            XCTAssertLessThan(sky.center.y, hover.y)
        }
    }

    func testLumiSaysWhereSheArrived() {
        XCTAssertTrue(LumiPlace.wolkenland.welcome.contains("Wolkenland"))
        XCTAssertTrue(LumiPlace.fluesterwald.welcome.contains("Flüsterwald"))
        XCTAssertTrue(LumiPlace.maerchendorf.welcome.contains("Märchendorf"))
        XCTAssertTrue(LumiPlace.geheimesBaumhaus.welcome.contains("geheimen Baumhaus"))
        XCTAssertTrue(LumiPlace.baumhaus.welcome.contains("Baumhaus"))
        for place in LumiPlace.allCases {
            let words = place.welcome.split(separator: " ").count
            XCTAssertLessThanOrEqual(words, 45, "\(place) begrüßt zu lang")
            XCTAssertTrue(place.announceNote.hasSuffix(place.arrivalNote))
            XCTAssertTrue(place.announceNote.contains("wo ihr jetzt seid"))
        }
    }

    @MainActor
    func testJavaScriptCallsNeverReturnUndefined() {
        let script = Lumi3DFigure.callScript
        XCTAssertTrue(script.contains("result === undefined"))
        XCTAssertTrue(script.contains("catch (error)"))
    }

    /// Absturz 0.12.0: Die Gesten-Erkenner der WebView zusammen mit SwiftUI-Gesten ließen UIKit abbrechen.
    /// Die WebView nimmt deshalb nie selbst Touches an; Berührungen kommen über `touch(_:at:)`.
    @MainActor
    func testWebViewNeverTakesTouchesItself() {
        let figure = Lumi3DFigure(startsAsleep: true)
        XCTAssertFalse(figure.webView.isUserInteractionEnabled)
        figure.setAllowsTouches(true)
        XCTAssertTrue(figure.allowsTouches)
        XCTAssertFalse(figure.webView.isUserInteractionEnabled)
        figure.setAllowsTouches(false)
        XCTAssertFalse(figure.allowsTouches)
    }
}
