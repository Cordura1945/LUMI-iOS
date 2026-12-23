import XCTest
@testable import LUMI

/// Kinder fragen, umschreiben und nuscheln. Grundlage: Hans' Test vom 23.12.2026.
final class ChildWishTests: XCTestCase {
    private func expect(_ wish: ChildWish?, _ sentences: [String], file: StaticString = #filePath, line: UInt = #line) {
        for sentence in sentences {
            XCTAssertEqual(Heard(sentence).wish, wish, sentence, file: file, line: line)
        }
    }

    // MARK: - Fliegen

    func testFlyingSomewhereWithoutNamingAPlace() {
        expect(.travelAnywhere, [
            "Können wir irgendwo hinfliegen?", "Können wir irgendwohin fliegen", "Kannst du mit mir wegfliegen?", "Flieg mit mir weg", "Wollen wir fliegen?",
            "Lass uns fliegen", "Ich will fliegen", "Ich möchte mit dir fliegen", "Wohin fliegen wir?", "Wo fliegen wir hin?", "Können wir woanders hin",
            "Können wir nicht mal wegfliegen?", "Du Lumi, können wir fliegen", "wir fliegen los", "fliegen", "losfliegen", "Können wir einen Ausflug machen",
            "Können wir verreisen", "Nimm mich mit", "Lumi flieg weg", "Fliegen wir zusammen",
            "Könnten wir mal zusammen wegfliegen", "Lumi, ich möchte wegfliegen", "Fliegen wir weg", "Flieg los", "Wann fliegen wir?", "Kannst du mich mitnehmen",
            "Ich hab Lust zu fliegen"
        ])
    }

    func testPlacesInChildrensWords() {
        expect(.travel(.maerchendorf), [
            "Können wir in die Märchenwelt?", "Können wir in die Märchenwelt fliegen", "Ich will ins Märchenland", "Märchendorf", "ins Märchendorf", "Merchendorf bitte",
            "Kannst du mit mir ins Märchendorf fliegen?", "Flieg zu den Märchen", "Wie kommen wir ins Märchendorf?", "Märchen Dorf fliegen", "zur Märchenwelt",
            "Ich möchte in die Märchenwelt", "Können wir in Märchenwelt", "Können wir mal in die Märchenstadt gehen", "Fliegen Märchenland"
        ])
        expect(.travel(.fluesterwald), [
            "Können wir in den Flüsterwald?", "Können wir zum Flüsterwald", "Darf ich in den Flüsterwald", "Flüster Wald", "Düsterwald fliegen", "Füsterwald", "Süsterwald",
            "Können wir in den Wald fliegen", "Ich will in den Wald", "Ab in den Flüsterwald", "Können wir nicht in den Flüsterwald fliegen?", "Lumi Flüsterwald",
            "Fliegst du mit mir in den Flüsterwald"
        ])
        expect(.travel(.wolkenland), [
            "Können wir ins Wolkenland", "Flieg zu den Wolken", "Können wir in den Himmel fliegen", "Wokenland", "Wolken Land", "Ich will zu den Wolken", "Wolkenwelt fliegen"
        ])
        expect(.travel(.geheimesBaumhaus), ["Können wir ins geheime Baumhaus", "Flieg zum geheimen Baumhaus", "Ich will durch das Fernrohr gucken"])
        expect(.travel(.baumhaus), ["Können wir nach Hause", "Ich will wieder nach Hause", "Flieg zurück", "Können wir wieder heim", "Können wir zurück ins Baumhaus"])
    }

    func testNoTravelWhenTheChildOnlyTalks() {
        for sentence in [
            "Ich will nicht fliegen", "Ich will nicht in den Wald", "Können wir bitte nicht wegfliegen", "Warum fliegen Vögel?", "Ein Vogel fliegt weg", "Das Flugzeug fliegt weg",
            "Wir waren gestern im Wald", "Ich war mit Papa im Wald", "Wir fliegen in den Urlaub", "Morgen gehen wir mit Mama in den Wald", "Die Wolken sind schön",
            "Was ist im Flüsterwald?", "Ich habe im Wald einen Igel gesehen", "Erzähl mir ein Märchen", "Ich bin zu Hause", "Wir essen Reis", "Ich will in den Kindergarten",
            "Kannst du die Wolken zählen", "Geh weg", "Der Mond ist am Himmel"
        ] {
            switch Heard(sentence).wish {
            case .travel, .travelAnywhere: XCTFail("Reise ohne Wunsch: \(sentence)")
            default: break
            }
        }
    }

    // MARK: - Laterne

    func testLantern() {
        expect(.lantern(on: false), [
            "Licht aus", "Kannst du dein Licht ausmachen?", "Kannst du das Licht aus machen", "Mach mal dein Licht aus", "Kannst du bitte die Lampe ausmachen", "Laterne aus",
            "Kannst du die Laterne ausschalten", "Licht ausmachen", "Mach die Laterne wieder aus", "Kannst du nicht mal das Licht ausmachen", "Hör auf zu leuchten",
            "Mach es dunkel", "Mach das Licht aus, es ist zu hell", "Laterna aus", "Ich will, dass das Licht aus geht", "Licht soll ausgehen",
            "Kannst du das Licht bei dir ausmachen", "Mach mal Licht aus", "Kannst du dein Lich ausmachen", "Tust du dein Licht aus"
        ])
        expect(.lantern(on: true), [
            "Licht an", "Kannst du dein Licht anmachen?", "Mach die Laterne an", "Kannst du leuchten?", "Leuchte mal", "Mach das Licht an, es ist dunkel", "Mach mal hell",
            "Kannst du die Lampe wieder anmachen"
        ])
        expect(nil, ["Mach das Licht nicht an", "Warum ist deine Laterne an?", "Das Licht ist aus", "Mama hat das Licht ausgemacht", "Es ist dunkel"])
    }

    // MARK: - Bewegungen

    func testMovesAskedAsQuestions() {
        expect(.move(.huepfen), [
            "Kannst du hüpfen?", "Hüpf hoch", "Kannst du auch hüpfen", "Kannst du mal springen", "Hüpfst du mal?", "Wie hoch kannst du hüpfen?", "Kannst du hupfen",
            "Lumi hüpfen", "Kannst du hupsen", "Hüpf mal ganz hoch in die Luft", "Ich will, dass du hüpfst", "Hops mal", "Magst du hüpfen", "Hüpfen bitte", "Können wir hüpfen",
            "Du kannst hüpfen", "Kannst du hoch hüpfen", "Noch mal hüpfen", "Kannst du einen großen Sprung machen", "Spring"
        ])
        expect(.move(.drehen), ["Kannst du dich drehen?", "Dreh dich", "Dreh dich mal im Kreis", "Kannst du tanzen?", "Tanz mal"])
        expect(.move(.winken), ["Kannst du winken?", "Wink mal", "Winke winke"])
        expect(.move(.fliegen), ["Kannst du fliegen?", "Flieg mal", "Flieg hoch", "Flieg", "Kannst du ganz hoch fliegen"])
        expect(.move(.rundflug), ["Flieg mal eine Runde", "Kannst du im Kreis fliegen"])
        expect(.move(.fluegel_schlagen), ["Kannst du mit den Flügeln schlagen?", "Flatter mal"])
        expect(.move(.kuscheln), ["Können wir kuscheln?", "Kannst du mich umarmen"])
        expect(nil, [
            "Der Frosch hüpft", "Ich kann schon hüpfen", "Ich bin heute gesprungen", "Können Hasen hüpfen?", "Warum hüpfen Frösche?", "Hüpf nicht",
            "Mein Kuscheltier heißt Bobo", "Können Pinguine fliegen?"
        ])
    }

    // MARK: - Im Gespräch

    func testFlyingAnywhereReallyTakesOffAndVisitsDifferentPlaces() {
        var dialogue = LocalLumiDialogue()
        var places: Set<LumiPlace> = []
        for _ in 0..<4 {
            let reply = dialogue.respond(to: "Können wir irgendwo hinfliegen?")
            guard case .travel(let place)? = reply.tools.first else { return XCTFail("Lumi fliegt nicht los") }
            XCTAssertNotNil(LumiScript.recording(for: reply.text), reply.text)
            places.insert(place)
        }
        XCTAssertEqual(places.count, 4)
        XCTAssertFalse(places.contains(.baumhaus))
    }

    func testYesToAnOfferAndOtherWishesInBetween() {
        var dialogue = LocalLumiDialogue()
        _ = dialogue.respond(to: "Was ist im Flüsterwald?")
        XCTAssertEqual(dialogue.pendingOffer, .travel(.fluesterwald))
        XCTAssertEqual(dialogue.respond(to: "Ja flieg").tools, [.travel(.fluesterwald)])
        _ = dialogue.respond(to: "Ich habe Angst")
        XCTAssertEqual(dialogue.respond(to: "Kannst du bitte hüpfen").tools, [.move(.huepfen)])
        _ = dialogue.respond(to: "Rätsel")
        XCTAssertEqual(dialogue.respond(to: "Kannst du hüpfen").tools, [.move(.huepfen)])
        XCTAssertNotNil(dialogue.pendingRiddle, "Das Rätsel läuft weiter")
    }

    func testUnknownRequestGetsASuggestionInsteadOfDontKnow() {
        var dialogue = LocalLumiDialogue()
        XCTAssertTrue(LumiScript.bundled.variants(.suggestion).contains(dialogue.respond(to: "Kannst du kochen?").text))
        XCTAssertNotNil(dialogue.pendingOffer)
    }

    func testOtherReadingsOfTheSpeechRecognitionHelp() {
        let dialogue = LocalLumiDialogue()
        XCTAssertEqual(dialogue.bestHearing(of: ["Kannst du Hüte", "Kannst du hüpfen"]), "Kannst du hüpfen")
        XCTAssertEqual(dialogue.bestHearing(of: ["Kannst du hüpfen", "Kannst du Hüte"]), "Kannst du hüpfen")
        XCTAssertEqual(dialogue.bestHearing(of: ["Da war ein Dings", "Hilfe ein Dings"]), "Da war ein Dings", "Hinweise an Eltern nur aus der ersten Lesart")
        XCTAssertEqual(dialogue.bestHearing(of: []), "")
    }

    func testLumiWaitsBrieflyWhenMoreCouldFollow() {
        let dialogue = LocalLumiDialogue()
        XCTAssertEqual(dialogue.pause(after: "Können wir", patience: 2.5), 2.5)
        XCTAssertEqual(dialogue.pause(after: "Können wir fliegen", patience: 2.5), LocalLumiDialogue.calmPause)
        XCTAssertEqual(dialogue.pause(after: "Können wir in den Flüsterwald", patience: 2.5), LocalLumiDialogue.quickPause)
    }
}
