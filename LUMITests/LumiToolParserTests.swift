import XCTest
@testable import LUMI

final class LumiToolParserTests: XCTestCase {
    func testSetMood() throws {
        XCTAssertEqual(try LumiToolParser.parse(name: "set_mood", arguments: #"{"mood":"happy"}"#), .setMood(.happy))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "set_mood", arguments: #"{"mood":"wütend"}"#))
    }

    func testShowRiddleNeedsTwoToThreeChoices() throws {
        let call = try LumiToolParser.parse(
            name: "show_riddle",
            arguments: #"{"question":"Wer hoppelt?","hint":"Lange Ohren","choices":["Hase","Fisch"]}"#
        )
        XCTAssertEqual(call, .showRiddle(question: "Wer hoppelt?", hint: "Lange Ohren", choices: ["Hase", "Fisch"]))

        XCTAssertThrowsError(try LumiToolParser.parse(name: "show_riddle", arguments: #"{"question":"Wer?","choices":["Hase"]}"#))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "show_riddle", arguments: #"{"question":"Wer?","choices":["A","B","C","D"]}"#))
    }

    func testDuplicateChoicesAreRemoved() throws {
        let call = try LumiToolParser.parse(name: "set_quick_choices", arguments: #"{"buttons":["Ja!","ja!","Nein"]}"#)
        XCTAssertEqual(call, .setQuickChoices(["Ja!", "Nein"]))
    }

    func testEmptyQuickChoicesClearButtons() throws {
        XCTAssertEqual(try LumiToolParser.parse(name: "set_quick_choices", arguments: #"{"buttons":[]}"#), .setQuickChoices([]))
    }

    func testRememberFactAllowsOnlyHarmlessShortFacts() throws {
        XCTAssertEqual(try LumiToolParser.parse(name: "remember_fact", arguments: #"{"fact":"Mag Igel"}"#), .rememberFact("Mag Igel"))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "remember_fact", arguments: #"{"fact":"Wohnt in der Lindenstraße"}"#))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "remember_fact", arguments: #"{"fact":"Ist 5 Jahre"}"#))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "remember_fact", arguments: #"{"fact":"Hat einen sehr großen blauen Teddy"}"#))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "remember_fact", arguments: #"{"fact":"Geht in Kita Sonne"}"#))
    }

    func testAlertParentsFallsBackToOtherCategory() throws {
        XCTAssertEqual(
            try LumiToolParser.parse(name: "alert_parents", arguments: #"{"reason_category":"pain","short_note":"Knie tut weh"}"#),
            .alertParents(category: .pain, note: "Knie tut weh")
        )
        XCTAssertEqual(
            try LumiToolParser.parse(name: "alert_parents", arguments: #"{"reason_category":"unbekannt"}"#),
            .alertParents(category: .other, note: ParentAlertCategory.other.title)
        )
    }

    func testGoodnightWithoutArguments() throws {
        XCTAssertEqual(try LumiToolParser.parse(name: "trigger_goodnight", arguments: ""), .triggerGoodnight)
        XCTAssertEqual(try LumiToolParser.parse(name: "trigger_goodnight", arguments: "{}"), .triggerGoodnight)
    }

    func testUnknownToolAndBrokenJSON() {
        XCTAssertThrowsError(try LumiToolParser.parse(name: "open_url", arguments: "{}")) { error in
            XCTAssertEqual(error as? LumiToolError, .unknownTool("open_url"))
        }
        XCTAssertThrowsError(try LumiToolParser.parse(name: "set_mood", arguments: "{kaputt"))
    }
}
