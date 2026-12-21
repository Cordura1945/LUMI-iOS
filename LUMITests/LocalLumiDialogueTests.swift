import XCTest
@testable import LUMI

final class LocalLumiDialogueTests: XCTestCase {
    func testFluesterwaldUsesExistingTravelTool() {
        let reply = LocalLumiDialogue.reply(to: "Lass uns in den Flüsterwald fliegen!")
        XCTAssertEqual(reply.tools, [.travel(.fluesterwald)])
    }

    func testFearDoesNotTriggerTravelEvenWhenDestinationIsMentioned() {
        let reply = LocalLumiDialogue.reply(to: "Ich habe Angst, in den Flüsterwald zu fliegen.")
        XCTAssertEqual(reply.tools, [.setMood(.comfort), .move(.licht_an)])
    }

    func testNegatedTravelDoesNotTriggerTrip() {
        let reply = LocalLumiDialogue.reply(to: "Ich will nicht ins Wolkenland fliegen")
        XCTAssertTrue(reply.tools.isEmpty)
    }

    func testMoonAnswerDoesNotTriggerActions() {
        let reply = LocalLumiDialogue.reply(to: "Warum sieht der Mond aus wie eine Banane?")
        XCTAssertTrue(reply.text.contains("Sichel"))
        XCTAssertTrue(reply.tools.isEmpty)
    }

    func testStoryUsesExistingLocalCatalog() {
        XCTAssertEqual(LocalLumiDialogue.reply(to: "Erzähl mir eine Geschichte.").tools, [.playNestStory(storyID: nil)])
    }
}
