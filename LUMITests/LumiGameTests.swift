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
        var pictures: [String] = [
            "Wolke", "WolkeSchlaf", "Ballon", "Sonnengesicht", "SonnengesichtZu", "Farbtropfen", "TropfenGlanz", "Waldblatt", "Fisch", "PfoteHell",
            "Kartenruecken", "Kartenseite", "TruheZu", "TruheOffen", "Seifenblase", "Sternchen"
        ]
        for number in 1...5 { pictures.append("Klangwolke\(number)") }
        for resident in ForestWorldLife.Resident.allCases { pictures.append(resident.imageName) }
        for noise in ListeningGame.Noise.allCases { pictures.append(noise.imageName) }
        for trail in TracksGame.trails { pictures.append(trail.animal) }
        for resident in VillageWorldLife.residents { pictures.append(resident.image) }
        for thing in FairyTalePicker.things { pictures.append(thing.image) }
        for treasure in SecretWorldLife.Treasure.allCases { if let name = treasure.imageName { pictures.append(name) } }
        for game in LumiGame.allCases {
            if case .sprite(let name, _) = game.benchItem.picture { pictures.append(name) }
        }
        for name in pictures { XCTAssertNotNil(UIImage(named: name), "Bild fehlt: \(name)") }

        var moments: [String] = [
            "regenbogen_fertig", "klang_vor", "klang_du", "malweg_fertig", "nach_ende", "sonne", "ballon", "fisch", "geraeusch_start", "geraeusch_anders",
            "gluehwurm_fertig", "dorf_laterne", "paare_paar", "paare_fertig", "sternschnuppe", "andenken_neu"
        ]
        for game in LumiGame.allCases { if let moment = game.startMoment { moments.append(moment) } }
        for step in CopyLumiGame.steps { moments.append(step.moment) }
        for resident in ForestWorldLife.Resident.allCases { moments.append(resident.moment) }
        for noise in ListeningGame.Noise.allCases { moments.append(noise.moment) }
        for trail in TracksGame.trails { moments.append(trail.moment) }
        for resident in VillageWorldLife.residents { moments.append(resident.moment) }
        for treasure in SecretWorldLife.Treasure.allCases { moments.append(treasure.moment) }
        for figure in ConstellationGame.figures { moments.append(figure.moment) }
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
