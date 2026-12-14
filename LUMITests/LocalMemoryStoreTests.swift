import SwiftData
import XCTest
@testable import LUMI

final class LocalMemoryStoreTests: XCTestCase {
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

    func testAddProfileStoresNormalizedValues() throws {
        let draft = ChildProfileDraft(name: "  Mia  ", age: 4, topics: [.stars, .forestAnimals], avatar: .hare)
        let profile = try store.addProfile(from: draft)

        XCTAssertEqual(profile.name, "Mia")
        XCTAssertEqual(profile.age, 4)
        XCTAssertEqual(profile.favoriteTopics, [.stars, .forestAnimals])
        XCTAssertEqual(profile.avatar, .hare)
        XCTAssertEqual(try store.profiles().count, 1)
        XCTAssertEqual(try store.profile(id: profile.id)?.name, "Mia")
    }

    func testInvalidDraftIsNotStored() {
        XCTAssertThrowsError(try store.addProfile(from: ChildProfileDraft(name: "", age: 4))) { error in
            XCTAssertEqual(error as? ProfileValidationError, .emptyName)
        }
        XCTAssertEqual(try store.profileCount(), 0)
    }

    func testProfileLimitIsEnforced() throws {
        for index in 0..<LocalMemoryStore.maxProfiles {
            try store.addProfile(
                from: ChildProfileDraft(name: "Kind", age: 3),
                now: Date(timeIntervalSinceReferenceDate: Double(index))
            )
        }
        XCTAssertThrowsError(try store.addProfile(from: ChildProfileDraft(name: "Noch eins", age: 3))) { error in
            XCTAssertEqual(error as? ProfileValidationError, .profileLimitReached)
        }
    }

    func testProfilesAreSortedByCreationDate() throws {
        try store.addProfile(from: ChildProfileDraft(name: "Zweites"), now: Date(timeIntervalSinceReferenceDate: 200))
        try store.addProfile(from: ChildProfileDraft(name: "Erstes"), now: Date(timeIntervalSinceReferenceDate: 100))
        XCTAssertEqual(try store.profiles().map(\.name), ["Erstes", "Zweites"])
    }

    func testUpdateAndDeleteProfile() throws {
        let profile = try store.addProfile(from: ChildProfileDraft(name: "Ben", age: 5))
        try store.update(profile, from: ChildProfileDraft(name: "Benni", age: 6, topics: [.diggers], avatar: .tortoise))
        XCTAssertEqual(profile.name, "Benni")
        XCTAssertEqual(profile.age, 6)
        XCTAssertEqual(profile.favoriteTopics, [.diggers])

        XCTAssertThrowsError(try store.update(profile, from: ChildProfileDraft(name: "Benni", age: 9)))
        XCTAssertEqual(profile.age, 6)

        try store.delete(profile)
        XCTAssertEqual(try store.profileCount(), 0)
    }

    func testSettingsAreCreatedOnceWithDefaults() throws {
        let first = try store.settings()
        let second = try store.settings()
        XCTAssertEqual(first.persistentModelID, second.persistentModelID)
        XCTAssertEqual(first.voice, ParentSettingsLimits.defaultVoice)
        XCTAssertEqual(first.listeningPatienceSeconds, ParentSettingsLimits.defaultListeningPatience)
        XCTAssertEqual(first.dailyLimitMinutes, ParentSettingsLimits.defaultDailyLimitMinutes)
    }

    func testSaveSettingsClampsOutOfRangeValues() throws {
        let settings = try store.settings()
        settings.speechRate = 3
        settings.listeningPatienceSeconds = 0.5
        settings.dailyLimitMinutes = 500
        settings.voiceID = "unbekannt"
        try store.saveSettings(settings)

        XCTAssertEqual(settings.speechRate, ParentSettingsLimits.speechRate.upperBound)
        XCTAssertEqual(settings.listeningPatienceSeconds, ParentSettingsLimits.listeningPatience.lowerBound)
        XCTAssertEqual(settings.dailyLimitMinutes, ParentSettingsLimits.dailyLimitMinutes.upperBound)
        XCTAssertEqual(settings.voice, ParentSettingsLimits.defaultVoice)
    }

    func testDeleteAllDataRemovesEverythingAndRestoresDefaults() throws {
        try store.addProfile(from: ChildProfileDraft(name: "Mia"))
        try store.addProfile(from: ChildProfileDraft(name: "Ben"))
        let settings = try store.settings()
        settings.dailyLimitMinutes = 60
        try store.saveSettings(settings)

        try store.deleteAllData()

        XCTAssertEqual(try store.profileCount(), 0)
        let context = store.context
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ParentSettings>()), 1)
        XCTAssertEqual(try store.settings().dailyLimitMinutes, ParentSettingsLimits.defaultDailyLimitMinutes)
    }
}
