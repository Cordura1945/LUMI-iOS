import AVFoundation
import XCTest
@testable import LUMI

/// Sichert, dass Lumi offline immer mit ihrer Originalstimme sprechen kann.
final class LumiScriptTests: XCTestCase {
    private let script = LumiScript.bundled

    func testEverySentenceHasAPlayableRecording() throws {
        XCTAssertGreaterThan(script.allSentences.count, 200)
        for sentence in script.allSentences {
            let url = try XCTUnwrap(LumiScript.recording(for: sentence), "Aufnahme fehlt: \(sentence)")
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertGreaterThan(player.duration, 0.3, sentence)
            XCTAssertLessThan(player.duration, 20, sentence)
        }
    }

    func testEverySituationIsWritten() {
        for line in LumiScript.Line.allCases {
            XCTAssertFalse(script.variants(line).isEmpty, line.rawValue)
        }
        for place in LumiPlace.allCases {
            XCTAssertEqual(script.arrival(at: place), place.welcome)
            XCTAssertFalse(script.departure(to: place).isEmpty)
        }
        for topic in script.themen {
            if let behavior = topic.verhalten { XCTAssertNotNil(LumiBehavior(rawValue: behavior), topic.id) }
        }
    }

    func testWorldItemsMatchTheScript() {
        XCTAssertEqual(FairyTalePicker.things.map(\.name), script.maerchen.dinge)
        XCTAssertEqual(TelescopeView.animals.map(\.name), script.fernrohr.tiere)
        XCTAssertEqual(script.fairyTale(with: ["einen Schlüssel", "den Mond", "ein Boot"]).count, 5)
    }

    /// Jeder Satz, den der Dialog in vielen Gesprächen liefert, hat eine Aufnahme.
    func testDialogueOnlySaysRecordedSentences() {
        let known = Set(script.allSentences)
        let childSays = [
            "Hallo Lumi", "Wie geht es dir", "Was machst du gerade", "Ich hab dich lieb", "Mein Turm ist umgefallen", "Ja", "Nein", "Warum",
            "Ich war heute im Kindergarten", "Dann haben wir was gegessen", "Und das war so toll dort", "Ja gerne", "Hase", "Weiß nicht",
            "Warum ist der Himmel blau", "Wieso heißt das so", "Weil es immer so ist", "Erzähl einen Witz", "Sing ein Lied", "Zähl mal",
            "Flieg in den Flüsterwald", "Ich mag den dunklen Wald nicht", "Rätsel", "Hund", "Katze", "Mach das Licht an", "Dreh dich",
            "Ich bin müde", "Ja bitte", "Ich habe Angst", "Mir ist langweilig", "Ja", "Schnee", "Hm", "Gute Nacht"
        ]
        for place in LumiPlace.allCases {
            for start in 0..<4 {
                var dialogue = LocalLumiDialogue(place: place, firstRiddle: start)
                for sentence in childSays + childSays.reversed() {
                    let reply = dialogue.respond(to: sentence)
                    XCTAssertTrue(known.contains(reply.text), "\(sentence) → \(reply.text)")
                }
            }
        }
    }
}
