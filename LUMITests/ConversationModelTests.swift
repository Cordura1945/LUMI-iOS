import SwiftData
import XCTest
@testable import LUMI

@MainActor
final class ConversationModelTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LocalMemoryStore!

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
        ConversationModel(store: store, video: LumiVideoEngine(), mode: .demo(scene))
    }

    func testWithoutChildAsksToChooseInNest() async {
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

    func testDemoConversationShowsGreetingAndLogsOnHangUp() async throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4, topics: [.stars], avatar: .hare))
        let model = makeModel()
        await model.start(childID: child.id)

        XCTAssertEqual(model.phase, .live)
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertEqual(model.quickChoices, ["Eine Geschichte!", "Ein Rätsel!"])
        XCTAssertFalse(model.lumiLine.isEmpty)

        model.hangUp()
        XCTAssertEqual(model.phase, .ended(.hungUp))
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
        model.hangUp()
    }

    func testGoodnightWishEndsConversationGently() async throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4, topics: [.stars], avatar: .hare))
        let model = makeModel()
        await model.start(childID: child.id)
        model.quickWish(.goodnight)
        XCTAssertEqual(model.phase, .live)

        try await Task.sleep(for: .seconds(4))
        XCTAssertEqual(model.phase, .ended(.goodnight))
    }
}
