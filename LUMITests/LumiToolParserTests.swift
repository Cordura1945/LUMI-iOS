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

    func testEveryMoveIsUnderstoodAndHasSteps() throws {
        for move in LumiMove.allCases {
            XCTAssertEqual(try LumiToolParser.parse(name: "lumi_bewegung", arguments: #"{"bewegung":"\#(move.rawValue)"}"#), .move(move))
            XCTAssertFalse(move.steps.isEmpty, move.rawValue)
        }
        XCTAssertEqual(LumiMove.rundflug.steps, [.spin, .up, .left, .right, .center, .land])
        XCTAssertEqual(LumiMove.nickerchen.steps.last, .wake, "Ein Nickerchen endet immer wach")
    }

    func testFreeMovementCommand() throws {
        XCTAssertEqual(
            try LumiToolParser.parse(name: "lumi_bewegung", arguments: #"{"bewegung":"folge","befehl":"Hüpf zweimal nach links\nund dreh dich"}"#),
            .command("Hüpf zweimal nach links und dreh dich")
        )
        let tooLong = String(repeating: "hüpf ", count: 40)
        XCTAssertThrowsError(try LumiToolParser.parse(name: "lumi_bewegung", arguments: #"{"bewegung":"folge","befehl":"\#(tooLong)"}"#))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "lumi_bewegung", arguments: #"{"bewegung":"folge"}"#))
    }

    func testMixedFeelingsAndBehaviors() throws {
        XCTAssertEqual(
            try LumiToolParser.parse(name: "lumi_gefuehl", arguments: #"{"gefuehl":"traurig","zweites_gefuehl":"lieb","mischung":0.6,"staerke":1}"#),
            .mix([.traurig: 0.4, .lieb: 0.6])
        )
        XCTAssertEqual(
            try LumiToolParser.parse(name: "lumi_gefuehl", arguments: #"{"gefuehl":"froh","zweites_gefuehl":"froh"}"#),
            .feel(.froh, strength: 0.8),
            "Zweimal dasselbe Gefühl ist kein Gemisch"
        )
        XCTAssertThrowsError(try LumiToolParser.parse(name: "lumi_gefuehl", arguments: #"{"gefuehl":"froh","zweites_gefuehl":"gelangweilt"}"#))
        for behavior in LumiBehavior.allCases {
            XCTAssertEqual(try LumiToolParser.parse(name: "lumi_verhalten", arguments: #"{"verhalten":"\#(behavior.rawValue)"}"#), .behave(behavior))
            XCTAssertFalse(behavior.steps.isEmpty)
        }
        XCTAssertThrowsError(try LumiToolParser.parse(name: "lumi_verhalten", arguments: #"{"verhalten":"tanzen"}"#))
    }

    func testFeelingTool() throws {
        XCTAssertEqual(try LumiToolParser.parse(name: "lumi_gefuehl", arguments: #"{"gefuehl":"froh"}"#), .feel(.froh, strength: 0.8))
        XCTAssertEqual(try LumiToolParser.parse(name: "lumi_gefuehl", arguments: #"{"gefuehl":"staunen","staerke":2}"#), .feel(.staunen, strength: 1))
        XCTAssertEqual(try LumiToolParser.parse(name: "lumi_gefuehl", arguments: #"{"gefuehl":"traurig","staerke":"0,5"}"#), .feel(.traurig, strength: 0.5))
        XCTAssertEqual(try LumiToolParser.parse(name: "lumi_gefuehl", arguments: #"{"gefuehl":"lieb","staerke":0}"#), .feel(.lieb, strength: 0.2))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "lumi_gefuehl", arguments: #"{"gefuehl":"gelangweilt"}"#))
        XCTAssertEqual(Set(LumiEmotion.allCases.map(\.scriptName)), ["joy", "sad", "wonder", "mad", "fear", "love", "neutral"])
    }

    func testWorldTravel() throws {
        for place in LumiPlace.allCases {
            XCTAssertEqual(try LumiToolParser.parse(name: "lumi_welt", arguments: #"{"welt":"\#(place.rawValue)"}"#), .travel(place))
        }
        XCTAssertEqual(try LumiToolParser.parse(name: "lumi_welt", arguments: #"{"welt":"Märchendorf"}"#), .travel(.maerchendorf))
        XCTAssertEqual(try LumiToolParser.parse(name: "lumi_welt", arguments: #"{"welt":"geheimes Baumhaus"}"#), .travel(.geheimesBaumhaus))
        XCTAssertEqual(try LumiToolParser.parse(name: "lumi_welt", arguments: #"{"welt":"nach Hause"}"#), .travel(.baumhaus))
        XCTAssertThrowsError(try LumiToolParser.parse(name: "lumi_welt", arguments: #"{"welt":"Mond"}"#))
    }

    @MainActor
    func testAgentToolNamesAreAllUnderstood() {
        let samples = [
            "set_mood": #"{"mood":"happy"}"#,
            "lumi_bewegung": #"{"bewegung":"fliegen"}"#,
            "lumi_gefuehl": #"{"gefuehl":"froh","staerke":0.7}"#,
            "lumi_verhalten": #"{"verhalten":"mitgefuehl"}"#,
            "lumi_welt": #"{"welt":"maerchendorf"}"#,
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
