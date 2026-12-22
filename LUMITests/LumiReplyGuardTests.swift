import XCTest
@testable import LUMI

final class LumiReplyGuardTests: XCTestCase {
    func testOrdinarySentencesPass() {
        for sentence in ["Das verstehe ich.", "Soll ich meine Laterne anmachen?", "Der Igel rollt sich zu einer Kugel.", "Du kriegst ihn bestimmt wieder aufgebaut."] {
            XCTAssertEqual(LumiReplyGuard.check(sentence), .say(sentence))
        }
    }

    func testUnsuitableContentEndsTheAnswer() {
        for sentence in [
            "Der Drache ist tot.", "Ich bin deine beste Freundin.", "Wo wohnst du?", "Das ist unser Geheimnis.",
            "You can see the moon.", "Wolltest du ihn wieder 建en?", "Ich bin ein Sprachmodell.", "Gute Nacht, schlafen Sie leicht ein."
        ] {
            XCTAssertEqual(LumiReplyGuard.check(sentence), .stop, sentence)
        }
    }

    func testModelCannotClaimAppActions() {
        XCTAssertEqual(LumiReplyGuard.check("Ich mache meine Laterne an."), .skip)
        XCTAssertEqual(LumiReplyGuard.check("Wir fliegen jetzt ins Wolkenland."), .skip)
    }

    func testCleaningForSpeech() {
        XCTAssertEqual(LumiReplyGuard.clean("Lumi: **Oh**, wie schön! 😊"), "Oh, wie schön!")
        XCTAssertEqual(LumiReplyGuard.clean("Um 3 Uhr."), "Um 3 Uhr.")
    }

    func testSplitterWaitsForWholeSentences() {
        var splitter = SentenceSplitter()
        XCTAssertEqual(splitter.feed("Das ist z. B. ein "), [])
        XCTAssertEqual(splitter.feed("Baum. Magst"), ["Das ist z. B. ein Baum."])
        XCTAssertEqual(splitter.feed(" du ihn?"), [])
        XCTAssertEqual(splitter.finish(keepFragment: false), "Magst du ihn?")
    }

    func testCutOffRestIsDropped() {
        var splitter = SentenceSplitter()
        _ = splitter.feed("Das ist schön. Und dann")
        XCTAssertNil(splitter.finish(keepFragment: false))
    }
}
