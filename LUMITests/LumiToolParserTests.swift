import XCTest
@testable import LUMI

final class LumiToolParserTests: XCTestCase {
    func testSetMood() throws {
        XCTAssertEqual(try LumiToolParser.parse(name: "set_mood", arguments: #"{"mood":"happy"}"#), .setMood(.happy))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "set_mood", arguments: #"{"mood":"wütend"}"#))
    }

    func testPlayNestStory() throws {
        XCTAssertEqual(try LumiToolParser.parse(name: "play_nest_story", arguments: #"{"story":"fips"}"#), .playNestStory(storyID: "fips"))
        XCTAssertEqual(try LumiToolParser.parse(name: "play_nest_story", arguments: #"{"story":"Ida"}"#), .playNestStory(storyID: "ida"))
        XCTAssertEqual(try LumiToolParser.parse(name: "play_nest_story", arguments: #"{"story":"any"}"#), .playNestStory(storyID: nil))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "play_nest_story", arguments: "{}"))
    }

    func testButtonToolsOfTheOldAppAreUnknown() {
        XCTAssertThrowsError(try LumiToolParser.parse(name: "show_riddle", arguments: #"{"question":"Wer?","choices":["Hase","Fisch"]}"#))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "set_quick_choices", arguments: #"{"buttons":[]}"#))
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
