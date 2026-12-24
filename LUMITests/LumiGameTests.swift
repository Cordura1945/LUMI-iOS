import UIKit
import XCTest
@testable import LUMI

@MainActor
final class LumiGameTests: XCTestCase {
    func testEveryWorldHasSeveralGamesAndEveryGameHasOneWorld() {
        for place in LumiPlace.allCases where place != .baumhaus {
            XCTAssertGreaterThanOrEqual(LumiGame.games(in: place).count, 2, place.title)
            XCTAssertLessThanOrEqual(LumiGame.games(in: place).count, 4, "Mehr passt nicht auf die Bank: \(place.title)")
        }
        let all = LumiPlace.allCases.flatMap(LumiGame.games(in:))
        XCTAssertEqual(all.count, LumiGame.allCases.count)
        XCTAssertEqual(Set(all), Set(LumiGame.allCases))
    }

    /// Alles, was Lumi in den Spielen sagt, ist aufgenommen, und jedes Bild ist da.
    func testPicturesAndSentencesAreInTheApp() {
        var pictures = ["Wolke", "WolkeSchlaf", "Ballon", "Sonnengesicht", "SonnengesichtZu", "Farbtropfen", "TropfenGlanz", "Waldblatt", "Fisch", "Pfote",
                        "Kartenruecken", "Kartenseite", "TruheZu", "TruheOffen", "Seifenblase", "Sternchen"]
        pictures += (1...5).map { "Klangwolke\($0)" }
        pictures += ForestWorldLife.Resident.allCases.map(\.imageName) + ListeningGame.Noise.allCases.map(\.imageName) + TracksGame.trails.map(\.animal)
        pictures += VillageWorldLife.residents.map { $0.image } + FairyTalePicker.things.map { $0.image } + SecretWorldLife.Treasure.allCases.compactMap(\.imageName)
        for game in LumiGame.allCases {
            if case .sprite(let name, _) = game.benchItem.picture { pictures.append(name) }
        }
        for name in pictures { XCTAssertNotNil(UIImage(named: name), "Bild fehlt: \(name)") }

        var moments = LumiGame.allCases.compactMap(\.startMoment)
        moments += ["regenbogen_fertig", "klang_vor", "klang_du", "malweg_fertig", "nach_ende", "sonne", "ballon", "fisch", "geraeusch_start", "geraeusch_anders",
                    "gluehwurm_fertig", "dorf_laterne", "paare_paar", "paare_fertig", "sternschnuppe", "andenken_neu"]
        moments += CopyLumiGame.steps.map { $0.moment } + ForestWorldLife.Resident.allCases.map(\.moment) + ListeningGame.Noise.allCases.map(\.moment)
        moments += TracksGame.trails.map(\.moment) + VillageWorldLife.residents.map { $0.moment } + SecretWorldLife.Treasure.allCases.map(\.moment)
        moments += ConstellationGame.figures.map(\.moment)
        for moment in moments {
            let sentence = LumiScript.bundled.moment(moment)
            XCTAssertNotNil(sentence, moment)
            XCTAssertNotNil(sentence.flatMap { LumiScript.recording(for: $0) }, "Aufnahme fehlt: \(moment)")
        }
    }

    func testWorldEventsAreToldWithoutAConversation() {
        let events: [LumiWorldEvent] = [.cloudCollected(1), .cloudCollected(3), .leafLifted(frog: true), .leafLifted(frog: false), .telescope(animal: "ein Hase"),
                                        .fairyTale(["einen Schlüssel", "den Mond", "ein Boot"])]
        for event in events {
            let sentences = LumiScript.bundled.sentences(for: event)
            XCTAssertFalse(sentences.isEmpty)
            for sentence in sentences { XCTAssertNotNil(LumiScript.recording(for: sentence), sentence) }
        }
    }

    func testDrawnPathIsFlownEvenly() {
        let drawn = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 100, y: 0), CGPoint(x: 100, y: 100)]
        let path = FlightPath.resample(drawn, count: 21)
        XCTAssertEqual(path.count, 21)
        XCTAssertEqual(path.first, drawn.first)
        XCTAssertEqual(Double(path.last?.y ?? 0), 100, accuracy: 0.01)
        for (a, b) in zip(path, path.dropFirst()) {
            XCTAssertLessThanOrEqual(hypot(b.x - a.x, b.y - a.y), 10.01)
        }
        XCTAssertEqual(FlightPath.resample([.zero], count: 5), [.zero])
    }

    func testFirefliesFollowTheFinger() {
        let swarm = FireflySwarm(count: 12)
        let size = CGSize(width: 390, height: 844), finger = CGPoint(x: 80, y: 600)
        for frame in 0..<240 { swarm.advance(to: Double(frame) / 30, size: size, finger: finger, heart: false) }
        for fly in swarm.flies {
            XCTAssertLessThan(hypot(fly.position.x - finger.x, fly.position.y - finger.y), 160)
        }
    }

    /// Kleine Finger treffen jeden Stern: Abstand mindestens 60 Punkte auf dem kleinsten iPhone.
    func testStarsAreFarEnoughApart() {
        let side = 320 * 0.86
        for figure in ConstellationGame.figures {
            for (index, star) in figure.stars.enumerated() {
                for other in figure.stars.dropFirst(index + 1) {
                    XCTAssertGreaterThan(hypot(star.x - other.x, star.y - other.y) * side, 60, figure.moment)
                }
            }
        }
    }
}
