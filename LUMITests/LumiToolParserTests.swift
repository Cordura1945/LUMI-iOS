import XCTest
@testable import LUMI

final class LumiToolParserTests: XCTestCase {
    func testSetMood() throws {
        XCTAssertEqual(try LumiToolParser.parse(name: "set_mood", arguments: #"{"mood":"happy"}"#), .setMood(.happy))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "set_mood", arguments: #"{"mood":"wütend"}"#))
    }

    func testMoveAndFaceTools() throws {
        XCTAssertEqual(try LumiToolParser.parse(name: "lumi_bewegung", arguments: #"{"bewegung":"drehen"}"#), .move(.drehen))
        XCTAssertEqual(try LumiToolParser.parse(name: "lumi_bewegung", arguments: #"{"bewegung":"fluegel_schlagen"}"#), .move(.fluegel_schlagen))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "lumi_bewegung", arguments: #"{"bewegung":"tanzen"}"#))
        XCTAssertEqual(try LumiToolParser.parse(name: "lumi_gesicht", arguments: #"{"gesicht":"ueberrascht"}"#), .face(.ueberrascht))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "lumi_gesicht", arguments: #"{"gesicht":"wütend"}"#))
    }

    @MainActor
    func testAgentToolNamesAreAllUnderstood() {
        let samples = [
            "set_mood": #"{"mood":"happy"}"#,
            "lumi_bewegung": #"{"bewegung":"fliegen"}"#,
            "lumi_gesicht": #"{"gesicht":"lachen"}"#,
            "set_story_title": #"{"title":"Fips"}"#,
            "remember_fact": #"{"fact":"Mag Igel"}"#,
            "alert_parents": #"{"reason_category":"fear","short_note":"Angst"}"#,
            "play_nest_story": #"{"story":"any"}"#,
            "trigger_goodnight": "{}",
        ]
        XCTAssertEqual(Set(samples.keys), Set(ElevenLabsLumiSession.clientToolNames))
        for (name, arguments) in samples {
            XCTAssertNoThrow(try LumiToolParser.parse(name: name, arguments: arguments), name)
        }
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
