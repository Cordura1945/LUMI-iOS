import XCTest
@testable import LUMI

final class LumiNamesTests: XCTestCase {
    private let names = LumiNames.bundled

    func testEveryNameHasItsRecordings() {
        XCTAssertGreaterThan(names.namen.count, 400)
        for sentence in names.allSentences {
            XCTAssertNotNil(LumiScript.recording(for: sentence), "Aufnahme fehlt: \(sentence)")
        }
    }

    func testSpellingsThatSoundTheSame() {
        for (typed, sentence) in [("Mia", "Huhu, Mia!"), (" mia ", "Huhu, Mia!"), ("Mia-Sophie", "Huhu, Mia!"), ("Elva", "Huhu, Elva!"), ("Carlos", "Huhu, Carlos!")] {
            XCTAssertEqual(names.sentence(.hello, for: typed), sentence)
        }
        for (typed, other) in [("Karlos", "Carlos"), ("Sofie", "Sophie"), ("Lucas", "Lukas"), ("Lilly", "Lilli"), ("Hannah", "Hanna"), ("Jonah", "Jona")] {
            XCTAssertNotNil(names.recorded(typed), typed)
            XCTAssertEqual(names.recorded(typed), names.recorded(other), typed)
        }
        XCTAssertNotEqual(names.recorded("Ela"), names.recorded("Ella"))
        XCTAssertNotEqual(names.recorded("Lina"), names.recorded("Lena"))
    }

    func testUnknownNamesAreGreetedWithoutAName() {
        XCTAssertNil(names.recorded("Xyzzy"))
        XCTAssertNil(names.recorded(""))
        XCTAssertEqual(names.hello("Xyzzy"), names.ohneNamen)
        XCTAssertEqual(names.hello(nil), names.ohneNamen)
    }

    func testLumiUsesTheNameNowAndThen() {
        var dialogue = LocalLumiDialogue(childName: "Mia")
        let addresses = (0..<6).map { _ in dialogue.respond(to: "Kannst du hüpfen?").address }
        XCTAssertEqual(addresses, ["Na klar, Mia!", nil, nil, "Na klar, Mia!", nil, nil])
        XCTAssertNil(dialogue.respond(to: "Ich habe Angst").address)
        XCTAssertEqual(dialogue.respond(to: "Gute Nacht").text, "Gute Nacht, Mia!")

        var stranger = LocalLumiDialogue(childName: "Xyzzy")
        XCTAssertNil(stranger.respond(to: "Kannst du hüpfen?").address)
        XCTAssertTrue(LumiScript.bundled.variants(.goodnight).contains(stranger.respond(to: "Gute Nacht").text))
    }
}
