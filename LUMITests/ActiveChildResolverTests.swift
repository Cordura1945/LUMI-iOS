import SwiftData
import XCTest
@testable import LUMI

@MainActor
final class ActiveChildResolverTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LocalMemoryStore!
    private var defaults: UserDefaults!
    private var suiteName = ""

    override func setUp() async throws {
        try await super.setUp()
        container = LumiPersistence.makeInMemoryContainer()
        store = LocalMemoryStore(context: ModelContext(container))
        suiteName = "lumi-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        store = nil
        container = nil
        try await super.tearDown()
    }

    private var resolver: ActiveChildResolver {
        ActiveChildResolver(store: store, defaults: defaults)
    }

    func testNoProfileResolvesToNil() throws {
        XCTAssertNil(try resolver.resolve())
    }

    func testFirstProfileWithoutConversation() throws {
        let first = try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4), now: Date(timeIntervalSinceReferenceDate: 1))
        try store.addProfile(from: ChildProfileDraft(name: "Ben", age: 6), now: Date(timeIntervalSinceReferenceDate: 2))
        XCTAssertEqual(try resolver.resolve(), first.id)
    }

    func testChildOfLastConversationWins() throws {
        try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4), now: Date(timeIntervalSinceReferenceDate: 1))
        let ben = try store.addProfile(from: ChildProfileDraft(name: "Ben", age: 6), now: Date(timeIntervalSinceReferenceDate: 2))
        let log = try store.startConversation(childID: ben.id)
        try store.finishConversation(log, reason: .goodnight)
        XCTAssertEqual(try resolver.resolve(), ben.id)
    }

    func testParentChoiceWinsAndUnknownChoiceIsIgnored() throws {
        let mia = try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4), now: Date(timeIntervalSinceReferenceDate: 1))
        let ben = try store.addProfile(from: ChildProfileDraft(name: "Ben", age: 6), now: Date(timeIntervalSinceReferenceDate: 2))

        resolver.setPreferredChildID(ben.id)
        XCTAssertEqual(try resolver.resolve(), ben.id)

        resolver.setPreferredChildID(UUID())
        XCTAssertEqual(try resolver.resolve(), mia.id)

        resolver.setPreferredChildID(nil)
        XCTAssertNil(resolver.preferredChildID)
    }
}
