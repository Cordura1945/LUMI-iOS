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
        XCTAssertTrue(reply.text.contains("am Fenster") && reply.text.hasSuffix("Soll ich meine Laterne anmachen?"))
        XCTAssertFalse(reply.tools.contains { if case .travel = $0 { true } else { false } })
        XCTAssertTrue(reply.isOpen)
        XCTAssertEqual(dialogue.respond(to: "Ja").tools, [.move(.licht_an)])
    }

    func testMoonAnswerIsCorrectAndTriggersNothing() {
        let reply = LocalLumiDialogue.reply(to: "Warum sieht der Mond aus wie eine Banane?")
        XCTAssertTrue(reply.text.contains("Sonne"))
        XCTAssertEqual(reply.tools, [.behave(.nachdenken)])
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
        XCTAssertEqual(dialogue.pendingRiddle?.auswahl.count, 3)
        XCTAssertTrue(dialogue.respond(to: "der Wind").text.contains("Kleiner Tipp"))
        XCTAssertTrue(dialogue.respond(to: "Ein Bach").text.contains("der Bach"))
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
        for riddle in LumiScript.bundled.raetsel.values.flatMap({ $0 }) {
            let hits = riddle.auswahl.filter { choice in riddle.richtige.contains { LumiReplyGuard.fold(choice).hasPrefix($0) } }
            XCTAssertEqual(hits.count, 1, riddle.frage)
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

    // MARK: - Natürliches Gespräch

    func testTopicsAnswerDirectly() {
        for (sentence, word) in [("Ich habe einen Hund", "Wuff"), ("Meine Lieblingsfarbe ist blau", "Mütze"), ("Wir haben einen Schneemann gebaut", "Schnee"),
                                 ("Warum ist der Himmel blau?", "Sonnenlicht"), ("Morgen ist Weihnachten", "Weihnachten"), ("Wie heißt du?", "Lumi"),
                                 ("Kannst du fliegen?", "fliegen"), ("Wie geht es dir?", "prima")] {
            let reply = LocalLumiDialogue.reply(to: sentence)
            XCTAssertTrue(reply.text.contains(word), "\(sentence) → \(reply.text)")
            XCTAssertTrue(reply.isUnderstood, sentence)
        }
    }

    func testSadNewsNeverGetsACheerfulAnswer() {
        for sentence in ["Meine Oma ist gestorben", "Mein Hund ist tot", "Papa ist ausgezogen", "Keiner spielt mit mir", "Ich habe keine Freunde", "Ich vermisse Mama"] {
            let reply = LocalLumiDialogue.reply(to: sentence)
            XCTAssertTrue(reply.text.contains("tut mir leid"), "\(sentence) → \(reply.text)")
            XCTAssertFalse(reply.isOpen, sentence)
        }
        XCTAssertTrue(LocalLumiDialogue.reply(to: "Oma ist krank").text.contains("kümmern sich"))
        XCTAssertTrue(LocalLumiDialogue.reply(to: "Mama hat geschimpft").text.contains("streiten"))
    }

    func testLumiListensAndThenSuggestsSomething() {
        var dialogue = LocalLumiDialogue()
        let first = dialogue.respond(to: "Da war so ein komisches Dings")
        let second = dialogue.respond(to: "Und das hat gewackelt und gewackelt")
        XCTAssertNotEqual(first.text, second.text, "Lumi wiederholt sich nicht")
        _ = dialogue.respond(to: "Das stand einfach so herum")
        XCTAssertNotNil(dialogue.pendingOffer)
    }

    func testUnknownQuestionInvitesAnIdea() {
        var dialogue = LocalLumiDialogue()
        _ = dialogue.respond(to: "Warum wackelt das Dings so?")
        XCTAssertTrue(dialogue.awaitsIdea)
        XCTAssertTrue(LumiScript.bundled.variants(.praiseIdea).contains(dialogue.respond(to: "Weil jemand daran gezogen hat").text))
    }

    func testClearSentencesAreAnsweredQuicklyAndUnfinishedOnesGetTime() {
        let dialogue = LocalLumiDialogue()
        XCTAssertEqual(dialogue.pause(after: "Flieg in den Flüsterwald", patience: 2.5), LocalLumiDialogue.quickPause)
        XCTAssertEqual(dialogue.pause(after: "Ich möchte einen", patience: 2.5), 2.5)
        XCTAssertEqual(dialogue.pause(after: "Da war so ein komisches Dings", patience: 2.5), LocalLumiDialogue.calmPause)
    }
}
