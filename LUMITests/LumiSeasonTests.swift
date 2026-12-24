import AVFoundation
import UIKit
import XCTest
@testable import LUMI

@MainActor
final class LumiSeasonTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    private func season(_ year: Int, _ month: Int, _ day: Int, hour: Int = 9) throws -> LumiSeason {
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
        return LumiSeason.of(date, calendar: calendar)
    }

    func testFeastsFallOnTheirDays() throws {
        for (day, expected) in [(23, LumiSeason.advent), (24, .weihnachten), (25, .weihnachten), (26, .weihnachten), (27, .zwischenDenJahren), (31, .silvester)] {
            XCTAssertEqual(try season(2026, 12, day), expected, "\(day).12.")
        }
        XCTAssertEqual(try season(2026, 12, 24, hour: 0), .weihnachten)
        XCTAssertEqual(try season(2026, 12, 26, hour: 23), .weihnachten)
        XCTAssertEqual(try season(2027, 1, 1), .silvester)
        XCTAssertEqual(try season(2027, 1, 2), .winter)
        XCTAssertEqual(try season(2027, 10, 31), .halloween)
        XCTAssertEqual(try season(2027, 11, 11), .laternentag)
        XCTAssertEqual(try season(2027, 7, 10), .sommer)
        XCTAssertEqual(try season(2027, 9, 20), .herbst)
    }

    func testMovableFeastsFollowEaster() throws {
        XCTAssertTrue(LumiSeason.easterSunday(in: 2026) == (4, 5))
        XCTAssertTrue(LumiSeason.easterSunday(in: 2027) == (3, 28))
        XCTAssertTrue(LumiSeason.easterSunday(in: 2030) == (4, 21))
        XCTAssertEqual(try season(2027, 3, 26), .ostern, "Karfreitag")
        XCTAssertEqual(try season(2027, 3, 29), .ostern, "Ostermontag")
        XCTAssertEqual(try season(2027, 3, 30), .fruehling)
        XCTAssertEqual(try season(2027, 2, 8), .fasching, "Rosenmontag")
        XCTAssertEqual(try season(2027, 2, 10), .winter, "Aschermittwoch")
    }

    func testOnlyChristmasBringsTheRedHatAndPresents() {
        XCTAssertEqual(LumiSeason.weihnachten.hat, "weihnacht")
        XCTAssertNil(LumiSeason.advent.hat)
        XCTAssertEqual(LumiSeason.allCases.filter(\.hasPresents), [.weihnachten])
    }

    /// Jedes Requisit, jeder Klang und jeder Satz, den das Zimmer braucht, ist wirklich in der App.
    func testEverythingTheRoomNeedsIsInTheApp() {
        for season in LumiSeason.allCases {
            XCTAssertNotNil(UIImage(named: season.sleepingPicture), season.rawValue)
            XCTAssertNotNil(LumiScript.bundled.moment(season.greetingID), season.rawValue)
        }
        var pictures: [String] = [
            "Schneemann", "Lichterkette", "LichterketteLicht", "Adventsstern", "AdventssternLicht", "Sternengirlande", "Wimpelkette", "Laternenkette",
            "Regalbrett", "Maus", "Strumpf", "Weihnachtsbaum", "WeihnachtsbaumLichter", "Blumenvase", "Herbstkorb", "Kuerbis",
            "Bank", "Bilderrahmen", "Redelaterne", "RedelaterneLicht"
        ]
        for index in LumiRoomDecor.eggs.indices { pictures.append("Osterei\(index + 1)") }
        for souvenir in LumiSouvenir.allCases { pictures.append(souvenir.imageName) }
        for surprise in LumiRoomModel.Surprise.allCases { pictures.append(surprise.imageName) }
        for present in LumiRoomModel.Present.allCases {
            pictures.append(present.imageName)
            pictures.append(present.imageName + "Offen")
        }
        for name in pictures {
            XCTAssertNotNil(UIImage(named: name), "Bild fehlt: \(name)")
        }
        for sound in LumiSounds.Sound.allCases {
            XCTAssertNotNil(LumiSounds.url(for: sound).flatMap { try? AVAudioPlayer(contentsOf: $0) }, "Klang fehlt: \(sound)")
        }
        var moments: [String] = ["maus", "schneemann", "baum_schmuck", "kissen", "strumpf_maus", "osterei", "regal_leer"]
        for souvenir in LumiSouvenir.allCases { moments.append(souvenir.momentID) }
        for surprise in LumiRoomModel.Surprise.allCases { moments.append(surprise.momentID) }
        for moment in moments {
            XCTAssertNotNil(LumiScript.bundled.moment(moment), moment)
        }
    }

    func testPresentsBringSomethingDifferentEachTime() {
        let room = LumiRoomModel()
        let found = [LumiRoomModel.Present.rot, .blau, .gruen, .rot].compactMap { room.unwrap($0) }
        XCTAssertEqual(Set(found).count, 4)
        XCTAssertNil(room.unwrap(.rot), "Ein offenes Päckchen bleibt erst einmal offen")
    }

    func testTheShelfRemembersEachFindOnce() throws {
        let name = "LumiSeasonTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        let shelf = LumiShelf(defaults: defaults)
        XCTAssertTrue(shelf.add(.feder))
        XCTAssertFalse(shelf.add(.feder))
        shelf.add(.kiesel)
        XCTAssertEqual(LumiShelf(defaults: defaults).found, [.feder, .kiesel])
    }

    func testEveryWorldHangsOnTheHomeScreen() {
        XCTAssertEqual(Set(LumiHomeMenu.destinations.map { $0.place }), Set(LumiPlace.allCases).subtracting([.baumhaus]))
    }
}
