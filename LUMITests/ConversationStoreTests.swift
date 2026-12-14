import SwiftData
import XCTest
@testable import LUMI

final class ConversationStoreTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LocalMemoryStore!

    override func setUp() {
        super.setUp()
        container = LumiPersistence.makeInMemoryContainer()
        store = LocalMemoryStore(context: ModelContext(container))
    }

    override func tearDown() {
        store = nil
        container = nil
        super.tearDown()
    }

    private func makeChild() throws -> ChildProfile {
        try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4, topics: [.stars], avatar: .hare))
    }

    func testConversationDurationCountsTowardsToday() throws {
        let child = try makeChild()
        let start = Date()
        let log = try store.startConversation(childID: child.id, now: start)
        try store.addStoryTitle("Fips der kleine Sternenkäfer", to: log)
        try store.addStoryTitle("Fips der kleine Sternenkäfer", to: log)
        try store.finishConversation(log, reason: .goodnight, now: start.addingTimeInterval(300))

        XCTAssertEqual(log.durationSeconds, 300, accuracy: 0.01)
        XCTAssertEqual(log.endReason, .goodnight)
        XCTAssertEqual(log.storyTitles, ["Fips der kleine Sternenkäfer"])
        XCTAssertEqual(try store.usedConversationSeconds(on: start), 300, accuracy: 0.01)

        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: start) ?? start
        XCTAssertEqual(try store.usedConversationSeconds(on: yesterday), 0)
    }

    func testFinishedConversationIsNotOverwritten() throws {
        let child = try makeChild()
        let start = Date()
        let log = try store.startConversation(childID: child.id, now: start)
        try store.finishConversation(log, reason: .hungUp, now: start.addingTimeInterval(60))
        try store.finishConversation(log, reason: .timeLimit, now: start.addingTimeInterval(600))
        XCTAssertEqual(log.endReason, .hungUp)
        XCTAssertEqual(log.durationSeconds, 60, accuracy: 0.01)
    }

    func testRememberFactFiltersAndLimits() throws {
        let child = try makeChild()
        XCTAssertTrue(try store.rememberFact("Mag Igel", for: child))
        XCTAssertTrue(try store.rememberFact("mag igel", for: child))
        XCTAssertFalse(try store.rememberFact("Telefonnummer ist geheim", for: child))
        XCTAssertEqual(child.rememberedFacts, ["Mag Igel"])

        for index in 0..<LocalMemoryStore.maxRememberedFacts {
            let word = String(repeating: "a", count: index + 1)
            try store.rememberFact("Mag \(word)", for: child)
        }
        XCTAssertEqual(child.rememberedFacts.count, LocalMemoryStore.maxRememberedFacts)
        XCTAssertFalse(child.rememberedFacts.contains("Mag Igel"))

        try store.removeFact("Mag a", from: child)
        XCTAssertFalse(child.rememberedFacts.contains("Mag a"))
    }

    func testAlertsAreStoredAndAcknowledged() throws {
        let child = try makeChild()
        let alert = try store.addParentAlert(childID: child.id, category: .pain, note: "Knie tut weh")
        XCTAssertEqual(try store.parentAlerts().count, 1)
        XCTAssertFalse(alert.isAcknowledged)
        try store.acknowledge(alert)
        XCTAssertTrue(alert.isAcknowledged)
    }

    func testDeletingProfileRemovesItsConversationsAndAlerts() throws {
        let child = try makeChild()
        _ = try store.startConversation(childID: child.id)
        try store.addParentAlert(childID: child.id, category: .fear, note: "Angst vor Gewitter")
        try store.delete(child)
        XCTAssertTrue(try store.conversations().isEmpty)
        XCTAssertTrue(try store.parentAlerts().isEmpty)
    }

    func testDeleteAllDataRemovesConversationsAndAlerts() throws {
        let child = try makeChild()
        _ = try store.startConversation(childID: child.id)
        try store.addParentAlert(childID: child.id, category: .danger, note: "Hinweis")
        try store.deleteAllData()
        XCTAssertTrue(try store.conversations().isEmpty)
        XCTAssertTrue(try store.parentAlerts().isEmpty)
        XCTAssertEqual(try store.profileCount(), 0)
    }
}
