import XCTest
@testable import LUMI

final class ChildProfileDraftTests: XCTestCase {
    func testValidDraftHasNoErrors() {
        let draft = ChildProfileDraft(name: "Mia", age: 4, topics: [.stars], avatar: .hare)
        XCTAssertTrue(draft.isValid)
        XCTAssertEqual(draft.validationErrors, [])
    }

    func testNameIsTrimmedAndWhitespaceCollapsed() {
        let draft = ChildProfileDraft(name: "  Anna   Lena  ")
        XCTAssertEqual(draft.normalizedName, "Anna Lena")
    }

    func testEmptyOrWhitespaceNameIsRejected() {
        XCTAssertEqual(ChildProfileDraft(name: "").validationErrors, [.emptyName])
        XCTAssertEqual(ChildProfileDraft(name: "    ").validationErrors, [.emptyName])
    }

    func testNameLongerThanTwentyCharactersIsRejected() {
        let draft = ChildProfileDraft(name: String(repeating: "a", count: 21))
        XCTAssertEqual(draft.validationErrors, [.nameTooLong])
        XCTAssertTrue(ChildProfileDraft(name: String(repeating: "a", count: 20)).isValid)
    }

    func testUmlautsHyphenAndApostropheAreAllowed() {
        XCTAssertTrue(ChildProfileDraft(name: "Jörg-Ümit").isValid)
        XCTAssertTrue(ChildProfileDraft(name: "Zoë").isValid)
        XCTAssertTrue(ChildProfileDraft(name: "D'Artagnan").isValid)
    }

    func testDigitsAndSymbolsAreRejected() {
        XCTAssertEqual(ChildProfileDraft(name: "Mia123").validationErrors, [.invalidNameCharacters])
        XCTAssertEqual(ChildProfileDraft(name: "mia@mail.de").validationErrors, [.invalidNameCharacters])
    }

    func testAgeOutsideTwoToSevenIsRejected() {
        XCTAssertEqual(ChildProfileDraft(name: "Mia", age: 1).validationErrors, [.ageOutOfRange])
        XCTAssertEqual(ChildProfileDraft(name: "Mia", age: 8).validationErrors, [.ageOutOfRange])
        XCTAssertTrue(ChildProfileDraft(name: "Mia", age: 2).isValid)
        XCTAssertTrue(ChildProfileDraft(name: "Mia", age: 7).isValid)
    }

    func testToggleAllowsAtMostThreeTopics() {
        var draft = ChildProfileDraft(name: "Ben")
        draft.toggle(.stars)
        draft.toggle(.diggers)
        draft.toggle(.dinosaurs)
        draft.toggle(.music)
        XCTAssertEqual(draft.topics, [.stars, .diggers, .dinosaurs])
        XCTAssertFalse(draft.canAddMoreTopics)

        draft.toggle(.diggers)
        XCTAssertEqual(draft.topics, [.stars, .dinosaurs])
        XCTAssertTrue(draft.canAddMoreTopics)
    }

    func testMoreThanThreeTopicsIsRejected() {
        let draft = ChildProfileDraft(name: "Ben", topics: [.stars, .diggers, .dinosaurs, .music])
        XCTAssertEqual(draft.validationErrors, [.tooManyTopics])
    }
}
