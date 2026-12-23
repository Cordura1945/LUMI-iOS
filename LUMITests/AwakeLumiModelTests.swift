import SwiftData
import XCTest
@testable import LUMI

@MainActor
final class AwakeLumiModelTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LocalMemoryStore!
    private var narrators: [FakeNarrator] = []

    override func setUp() async throws {
        try await super.setUp()
        container = LumiPersistence.makeInMemoryContainer()
        store = LocalMemoryStore(context: ModelContext(container))
        narrators = []
        UserDefaults.standard.removeObject(forKey: ActiveChildResolver.defaultsKey)
    }

    override func tearDown() async throws {
        store = nil
        container = nil
        narrators = []
        try await super.tearDown()
    }

    private func makeModel(scene: DemoRealtimeSession.Scene) -> AwakeLumiModel {
        AwakeLumiModel(
            store: store,
            video: LumiVideoEngine(),
            realtimeMode: .demo(scene),
            catalog: ConversationModelTests.testCatalog
        ) { [weak self] _ in
            let narrator = FakeNarrator()
            self?.narrators.append(narrator)
            return narrator
        }
    }

    func testWithoutProfileAsksParents() async {
        let model = makeModel(scene: .greeting)
        await model.begin()
        XCTAssertEqual(model.mode, .parentNeeded(.noChildProfile))
        XCTAssertNil(model.conversation)
    }

    func testStartsTalkingWithFirstProfile() async throws {
        try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4, topics: [.stars], avatar: .hare))
        let model = makeModel(scene: .greeting)
        await model.begin()
        XCTAssertEqual(model.mode, .talking)
        XCTAssertEqual(model.conversation?.phase, .live)
        model.stop()
        XCTAssertEqual(model.mode, .asleep)
    }

    func testStoryWishPlaysNestStoryThenLumiFallsAsleep() async throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Ben", age: 5, topics: [.stars], avatar: .tortoise))
        let model = makeModel(scene: .story)
        var fellAsleep = 0
        model.onFallAsleep = { fellAsleep += 1 }
        await model.begin()

        try await Task.sleep(for: .seconds(6))
        XCTAssertEqual(model.mode, .story(ConversationModelTests.testCatalog.stories[0]))
        XCTAssertEqual(narrators.count, 1)
        XCTAssertEqual(narrators.first?.playCount, 1)
        XCTAssertEqual(try store.storyListens(childID: child.id).first?.storyID, "fips")
        XCTAssertEqual(fellAsleep, 0)

        narrators.first?.finish()
        try await Task.sleep(for: .seconds(AwakeLumiModel.pauseBeforeSleepSeconds + 0.5))
        XCTAssertEqual(model.mode, .asleep)
        XCTAssertEqual(fellAsleep, 1)
    }

    func testDailyLimitFallsBackToNestStory() async throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Ben", age: 6, topics: [.diggers], avatar: .tortoise))
        let settings = try store.settings()
        settings.dailyLimitMinutes = 10
        try store.saveSettings(settings)
        let log = try store.startConversation(childID: child.id, now: Date().addingTimeInterval(-600))
        try store.finishConversation(log, reason: .goodnight, now: Date())

        let model = makeModel(scene: .greeting)
        await model.begin()
        guard case .story = model.mode else {
            return XCTFail("Erwartet: Nest-Geschichte statt Gespräch, war \(model.mode)")
        }
        XCTAssertEqual(narrators.first?.playCount, 1)
        model.stop()
    }

    func testGoodnightLetsLumiFallAsleep() async throws {
        try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4, topics: [.stars], avatar: .hare))
        let model = makeModel(scene: .goodnight)
        var fellAsleep = 0
        model.onFallAsleep = { fellAsleep += 1 }
        await model.begin()

        // Auf langsamen Build-Rechnern dauert das Einschlafen viel länger als die üblichen paar Sekunden.
        let deadline = Date.now.addingTimeInterval(120)
        while model.mode != .asleep, Date.now < deadline {
            try await Task.sleep(for: .milliseconds(200))
        }
        XCTAssertEqual(model.mode, .asleep)
        XCTAssertEqual(fellAsleep, 1)
    }

    func testStopDoesNotReportFallingAsleep() async throws {
        try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4, topics: [.stars], avatar: .hare))
        let model = makeModel(scene: .greeting)
        var fellAsleep = 0
        model.onFallAsleep = { fellAsleep += 1 }
        await model.begin()
        model.stop()
        XCTAssertEqual(fellAsleep, 0)
        XCTAssertNil(model.conversation)
    }
}
