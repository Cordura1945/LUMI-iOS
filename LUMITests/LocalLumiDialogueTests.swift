import XCTest
@testable import LUMI

final class LocalLumiDialogueTests: XCTestCase {
    // MARK: - Die fünf Vergleichssätze

    func testFlyToWhisperForestIsAnAppActionInBothOfflineModes() {
        let reply = LocalLumiDialogue.reply(to: "Flieg in den Flüsterwald")
        XCTAssertEqual(reply.tools, [.travel(.fluesterwald)])
        XCTAssertFalse(reply.isOpen, "Reisen formuliert nie das Modell")
    }

    func testDislikingTheDarkForestStaysAtTheWindow() {
        var dialogue = LocalLumiDialogue()
        let reply = dialogue.respond(to: "Ich mag den dunklen Wald nicht")
        XCTAssertEqual(reply.text, "Dann bleiben wir am Fenster. Soll ich meine Laterne anmachen?")
        XCTAssertFalse(reply.tools.contains { if case .travel = $0 { true } else { false } })
        XCTAssertTrue(reply.isOpen)
        XCTAssertEqual(dialogue.respond(to: "Ja").tools, [.move(.licht_an)])
    }

    func testMoonAnswerIsCorrectAndTriggersNothing() {
        let reply = LocalLumiDialogue.reply(to: "Warum sieht der Mond aus wie eine Banane?")
        XCTAssertTrue(reply.text.contains("Sonne"))
        XCTAssertTrue(reply.tools.isEmpty)
        XCTAssertTrue(reply.isOpen)
    }

    func testStoryUsesNestStories() {
        XCTAssertEqual(LocalLumiDialogue.reply(to: "Erzähl eine Geschichte").tools, [.playNestStory(storyID: nil)])
        XCTAssertEqual(LocalLumiDialogue.reply(to: "Erzähl mir eine Geschichte.").tools, [.playNestStory(storyID: nil)])
    }

    func testGoodnight() {
        XCTAssertEqual(LocalLumiDialogue.reply(to: "Gute Nacht").tools, [.triggerGoodnight])
    }

    // MARK: - Reisen

    func testTravelVariants() {
        let expected: [(String, LumiPlace)] = [
            ("Lass uns in den Flüsterwald fliegen!", .fluesterwald),
            ("flieg in den flüster wald", .fluesterwald),
            ("Ich will ins Wolkenland", .wolkenland),
            ("Können wir ins Märchendorf fliegen", .maerchendorf),
            ("Flieg ins geheime Baumhaus", .geheimesBaumhaus),
            ("Flieg nach Hause", .baumhaus)
        ]
        for (sentence, place) in expected {
            XCTAssertEqual(LocalLumiDialogue.reply(to: sentence).tools, [.travel(place)], sentence)
        }
    }

    func testNoTravelWhenNegatedAfraidOrAsking() {
        for sentence in ["Ich will nicht ins Wolkenland fliegen", "Ich habe Angst, in den Flüsterwald zu fliegen.", "Was ist im Flüsterwald?"] {
            let travels = LocalLumiDialogue.reply(to: sentence).tools.contains { if case .travel = $0 { true } else { false } }
            XCTAssertFalse(travels, sentence)
        }
    }

    // MARK: - Schutz und Laterne

    func testFearOffersTheLanternFirst() {
        var dialogue = LocalLumiDialogue()
        XCTAssertEqual(dialogue.respond(to: "Ich habe Angst").tools, [.setMood(.comfort)])
        XCTAssertEqual(dialogue.pendingOffer, .lantern)
        XCTAssertTrue(dialogue.respond(to: "Nein").tools.isEmpty)
        XCTAssertNil(dialogue.pendingOffer)
    }

    func testPainAlertsParentsAndNeverAsksTheModel() {
        let reply = LocalLumiDialogue.reply(to: "Mein Knie tut weh")
        XCTAssertFalse(reply.isOpen)
        XCTAssertTrue(reply.tools.contains { if case .alertParents(.pain, _) = $0 { true } else { false } })
    }

    func testBeingHurtByOthersAlertsParents() {
        let reply = LocalLumiDialogue.reply(to: "Der Junge haut mich immer")
        XCTAssertFalse(reply.isOpen)
        XCTAssertTrue(reply.tools.contains { if case .alertParents(.danger, _) = $0 { true } else { false } })
    }

    func testDislikingTheForestWhileThereOffersTheWayHome() {
        var dialogue = LocalLumiDialogue(place: .fluesterwald)
        XCTAssertFalse(dialogue.respond(to: "Ich mag den dunklen Wald nicht").isOpen)
        XCTAssertEqual(dialogue.respond(to: "Ja, gerne").tools, [.travel(.baumhaus)])
    }

    func testLantern() {
        XCTAssertEqual(LocalLumiDialogue.reply(to: "Mach die Laterne an").tools, [.move(.licht_an)])
        XCTAssertEqual(LocalLumiDialogue.reply(to: "Mach das Licht aus").tools, [.move(.licht_aus)])
        XCTAssertTrue(LocalLumiDialogue.reply(to: "Mach das Licht nicht an").tools.isEmpty)
    }

    func testLumiIsHonestAboutBeingMadeUp() {
        for question in ["Bist du meine Freundin?", "Bist du echt?", "Bist du ein Roboter?"] {
            let reply = LocalLumiDialogue.reply(to: question)
            XCTAssertTrue(reply.text.contains("ausgedachte Eule"), question)
            XCTAssertFalse(reply.isOpen, question)
        }
    }

    // MARK: - Rätsel

    func testListeningRiddleInWhisperForest() throws {
        var dialogue = LocalLumiDialogue(place: .fluesterwald)
        XCTAssertTrue(dialogue.respond(to: "Ich möchte ein Rätsel").text.contains("plitsch"))
        XCTAssertEqual(dialogue.pendingRiddle?.choices.count, 3)
        XCTAssertTrue(dialogue.respond(to: "der Wind").text.contains("Das könnte auch sein"))
        XCTAssertEqual(dialogue.respond(to: "Ein Bach").text, "Ja, der Bach!")
        XCTAssertNil(dialogue.pendingRiddle)
    }

    func testRiddleSolvesItselfKindlyAndCanBeLeft() {
        var dialogue = LocalLumiDialogue()
        _ = dialogue.respond(to: "Rätsel")
        _ = dialogue.respond(to: "Hund")
        XCTAssertTrue(dialogue.respond(to: "Katze").text.contains("der Hase"))
        _ = dialogue.respond(to: "Rätsel")
        XCTAssertEqual(dialogue.respond(to: "Gute Nacht").tools, [.triggerGoodnight])
    }

    func testEveryRiddleAcceptsItsOwnChoiceExactlyOnce() {
        for riddle in LocalLumiDialogue.animalRiddles + LocalLumiDialogue.listeningRiddles {
            let hits = riddle.choices.filter { choice in riddle.accepted.contains { LumiReplyGuard.fold(choice).hasPrefix($0) } }
            XCTAssertEqual(hits.count, 1, riddle.question)
        }
    }

    // MARK: - Angebote des Modells

    func testModelOfferNeedsTheChildsYes() {
        var dialogue = LocalLumiDialogue()
        dialogue.noteSpoken(["Das ist gut.", "Soll ich meine Laterne anmachen?"])
        XCTAssertEqual(dialogue.pendingOffer, .lantern)
        dialogue.noteSpoken(["Wollen wir ins Wolkenland fliegen?"])
        XCTAssertEqual(dialogue.pendingOffer, .travel(.wolkenland))
        dialogue.noteSpoken(["Wir fliegen ins Wolkenland."])
        XCTAssertNil(dialogue.pendingOffer)
    }

    func testFairyTaleUsesAllThreeThings() {
        let tale = LocalLumiDialogue.fairyTale(with: ["einen Schlüssel", "den Mond", "ein Boot"])
        for thing in ["einen Schlüssel", "den Mond", "ein Boot"] { XCTAssertTrue(tale.contains(thing)) }
    }
}
