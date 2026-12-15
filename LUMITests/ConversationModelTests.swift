import SwiftData
import XCTest
@testable import LUMI

@MainActor
final class ConversationModelTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LocalMemoryStore!

    static let testCatalog = StoryCatalog(stories: [
        NestStory(id: "fips", title: "Fips, der kleine Sternenkäfer", teaser: "t", systemImage: "sparkles", paragraphs: ["Eins."]),
        NestStory(id: "ida", title: "Igel Ida und das Mondblatt", teaser: "t", systemImage: "leaf.fill", paragraphs: ["Zwei."])
    ])

    override func setUp() async throws {
        try await super.setUp()
        container = LumiPersistence.makeInMemoryContainer()
        store = LocalMemoryStore(context: ModelContext(container))
    }

    override func tearDown() async throws {
        store = nil
        container = nil
        try await super.tearDown()
    }

    private func makeModel(scene: DemoRealtimeSession.Scene = .greeting) -> ConversationModel {
        ConversationModel(store: store, video: LumiVideoEngine(), mode: .demo(scene), catalog: Self.testCatalog)
    }

    func testWithoutChildReportsMissingProfile() async {
        let model = makeModel()
        await model.start(childID: nil)
        XCTAssertEqual(model.phase, .noChildSelected)
    }

    func testDailyLimitBlocksNewConversation() async throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Ben", age: 6, topics: [.diggers], avatar: .tortoise))
        let settings = try store.settings()
        settings.dailyLimitMinutes = 10
        try store.saveSettings(settings)
        let log = try store.startConversation(childID: child.id, now: Date().addingTimeInterval(-600))
        try store.finishConversation(log, reason: .hungUp, now: Date())

        let model = makeModel()
        await model.start(childID: child.id)
        XCTAssertEqual(model.phase, .dailyLimitReached)
    }

    func testDemoConversationGreetsAndLogsWhenLeft() async throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4, topics: [.stars], avatar: .hare))
        let model = makeModel()
        var phases: [ConversationModel.Phase] = []
        model.onPhaseChange = { phases.append($0) }
        await model.start(childID: child.id)

        XCTAssertEqual(model.phase, .live)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertFalse(model.lumiLine.isEmpty)

        model.leave()
        XCTAssertEqual(model.phase, .ended(.hungUp))
        XCTAssertEqual(phases.last, .ended(.hungUp))
        let logs = try store.conversations()
        XCTAssertEqual(logs.count, 1)
        XCTAssertEqual(logs.first?.endReason, .hungUp)
    }

    func testAlertSceneStoresParentAlert() async throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Lotta", age: 3, topics: [.seaCreatures], avatar: .fish))
        let model = makeModel(scene: .alert)
        await model.start(childID: child.id)
        try await Task.sleep(for: .seconds(4))

        XCTAssertEqual(model.alertNotice, ConversationModel.AlertNotice(category: .pain))
        XCTAssertEqual(try store.parentAlerts().first?.category, .pain)
        model.acknowledgeAlert()
        XCTAssertNil(model.alertNotice)
        model.leave()
    }

    func testGoodnightEndsConversationGently() async throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4, topics: [.stars], avatar: .hare))
        let model = makeModel(scene: .goodnight)
        await model.start(childID: child.id)
        XCTAssertEqual(model.phase, .live)

        try await Task.sleep(for: .seconds(6))
        XCTAssertEqual(model.phase, .ended(.goodnight))
    }

    func testNestStoryWishEndsConversationWithStory() async throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Ben", age: 5, topics: [.stars], avatar: .tortoise))
        let model = makeModel(scene: .story)
        await model.start(childID: child.id)

        try await Task.sleep(for: .seconds(6))
        XCTAssertEqual(model.phase, .ended(.story))
        XCTAssertEqual(model.requestedStory?.id, "fips")
        let log = try XCTUnwrap(store.conversations().first)
        XCTAssertEqual(log.endReason, .story)
        XCTAssertEqual(log.storyTitles, ["Fips, der kleine Sternenkäfer"])
    }
}
