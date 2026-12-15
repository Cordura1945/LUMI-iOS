import UIKit
import SwiftData
import XCTest
@testable import LUMI

final class StoryCatalogTests: XCTestCase {
    func testBundledCatalogHasThreeCompleteStories() {
        let stories = StoryCatalog.bundled.stories
        XCTAssertEqual(stories.count, 3)
        XCTAssertEqual(Set(stories.map(\.id)).count, 3, "IDs müssen eindeutig sein")
        for story in stories {
            XCTAssertFalse(story.title.isEmpty)
            XCTAssertFalse(story.teaser.isEmpty)
            XCTAssertGreaterThanOrEqual(story.paragraphs.count, 6, story.id)
            XCTAssertNotNil(UIImage(systemName: story.systemImage), "Unbekanntes Symbol \(story.systemImage)")
        }
    }

    func testStoriesHaveBedtimeLength() {
        for story in StoryCatalog.bundled.stories {
            XCTAssertGreaterThan(story.estimatedDuration, 120, story.id)
            XCTAssertLessThan(story.estimatedDuration, 300, story.id)
            XCTAssertTrue(story.paragraphs.last?.contains("Gute Nacht") == true, "\(story.id) endet ohne „Gute Nacht“")
        }
    }

    func testStoriesAvoidSensitiveQuestionsAndScaryWords() {
        let forbidden = ["Adresse", "Kindergarten", "Schule", "Geheimnis", "Monster", "Blut", "Angst", "gefährlich"]
        for story in StoryCatalog.bundled.stories {
            let text = story.paragraphs.joined(separator: " ")
            for word in forbidden {
                XCTAssertFalse(text.localizedCaseInsensitiveContains(word), "\(story.id) enthält „\(word)“")
            }
        }
    }

    func testDecodeSkipsIncompleteStories() throws {
        let json = """
        {"version": 1, "stories": [
          {"id": "a", "title": "Eins", "teaser": "t", "systemImage": "star.fill", "paragraphs": ["Hallo."]},
          {"id": "b", "title": "", "teaser": "t", "systemImage": "star.fill", "paragraphs": ["Hallo."]},
          {"id": "c", "title": "Drei", "teaser": "t", "systemImage": "star.fill", "paragraphs": []}
        ]}
        """
        let catalog = try StoryCatalog.decode(Data(json.utf8))
        XCTAssertEqual(catalog.stories.map(\.id), ["a"])
        XCTAssertEqual(catalog.story(id: "a")?.title, "Eins")
        XCTAssertNil(catalog.story(id: "b"))
    }

    func testDecodeRejectsBrokenFile() {
        XCTAssertThrowsError(try StoryCatalog.decode(Data("kein json".utf8)))
    }

    func testAudioFileNameAndMinutes() {
        let story = NestStory(id: "fips", title: "Fips", teaser: "t", systemImage: "sparkles", paragraphs: ["Eins zwei drei."])
        XCTAssertEqual(story.audioFileName, "story_fips")
        XCTAssertEqual(story.wordCount, 3)
        XCTAssertEqual(NestStory.displayMinutes(for: 10), 1)
        XCTAssertEqual(NestStory.displayMinutes(for: 200), 3)
    }

    func testMissingAudioFallsBackToSystemVoice() async {
        let story = NestStory(id: "gibt-es-nicht", title: "Test", teaser: "t", systemImage: "star.fill", paragraphs: ["Hallo."])
        let source = await MainActor.run { StoryNarratorFactory.makeNarrator(for: story).source }
        XCTAssertEqual(source, .systemVoice)
    }
}

@MainActor
final class FakeNarrator: StoryNarrator {
    let source: StoryNarrationSource
    var progress: Double = 0
    var duration: TimeInterval = 180
    var isPlaying = false
    var onFinish: (() -> Void)?

    private(set) var playCount = 0
    private(set) var pauseCount = 0
    private(set) var stopCount = 0
    private(set) var stepBackCount = 0

    init(source: StoryNarrationSource = .recordedVoice) {
        self.source = source
    }

    func play() {
        playCount += 1
        isPlaying = true
    }

    func pause() {
        pauseCount += 1
        isPlaying = false
    }

    func stop() {
        stopCount += 1
        isPlaying = false
        progress = 0
    }

    func stepBack() {
        stepBackCount += 1
        progress = max(0, progress - 0.1)
    }

    func finish() {
        isPlaying = false
        progress = 1
        onFinish?()
    }
}

@MainActor
final class StoryPlayerModelTests: XCTestCase {
    private let story = NestStory(id: "fips", title: "Fips", teaser: "t", systemImage: "sparkles", paragraphs: ["Eins.", "Zwei."])

    func testPlayPauseToggle() {
        let narrator = FakeNarrator()
        let model = StoryPlayerModel(story: story, narrator: narrator)
        XCTAssertEqual(model.state, .ready)

        model.togglePlayback()
        XCTAssertEqual(model.state, .playing)
        XCTAssertEqual(narrator.playCount, 1)

        model.togglePlayback()
        XCTAssertEqual(model.state, .paused)
        XCTAssertEqual(narrator.pauseCount, 1)

        model.togglePlayback()
        XCTAssertEqual(model.state, .playing)
        XCTAssertEqual(narrator.playCount, 2)
    }

    func testFirstPlayIsReportedOnlyOnce() {
        let model = StoryPlayerModel(story: story, narrator: FakeNarrator())
        var reported: [String] = []
        model.onFirstPlay = { reported.append($0.id) }

        model.play()
        model.pause()
        model.play()
        XCTAssertEqual(reported, ["fips"])
    }

    func testFinishShowsGoodnightState() {
        let narrator = FakeNarrator()
        let model = StoryPlayerModel(story: story, narrator: narrator)
        model.play()
        narrator.finish()
        XCTAssertEqual(model.state, .finished)
        XCTAssertEqual(model.progress, 1)
        XCTAssertEqual(model.remainingMinutes, 0)
    }

    func testFinishIsReported() {
        let narrator = FakeNarrator()
        let model = StoryPlayerModel(story: story, narrator: narrator)
        var finished = 0
        model.onFinish = { finished += 1 }
        model.play()
        narrator.finish()
        XCTAssertEqual(finished, 1)
    }

    func testExternalInterruptionPausesModel() {
        let narrator = FakeNarrator()
        let model = StoryPlayerModel(story: story, narrator: narrator)
        model.play()
        narrator.progress = 0.4
        narrator.isPlaying = false // z. B. ein Anruf hat die Wiedergabe angehalten
        model.refreshProgress()
        XCTAssertEqual(model.state, .paused)
        XCTAssertEqual(model.progress, 0.4, accuracy: 0.0001)
        XCTAssertEqual(model.remainingMinutes, 2)
    }

    func testStepBackOnlyWhileStarted() {
        let narrator = FakeNarrator()
        let model = StoryPlayerModel(story: story, narrator: narrator)
        model.stepBack()
        XCTAssertEqual(narrator.stepBackCount, 0)

        model.play()
        narrator.progress = 0.5
        model.stepBack()
        XCTAssertEqual(narrator.stepBackCount, 1)
        XCTAssertEqual(model.progress, 0.4, accuracy: 0.0001)
    }

    func testStopResetsUnfinishedStory() {
        let narrator = FakeNarrator()
        let model = StoryPlayerModel(story: story, narrator: narrator)
        model.play()
        narrator.progress = 0.3
        model.refreshProgress()
        model.stop()
        XCTAssertEqual(model.state, .ready)
        XCTAssertEqual(model.progress, 0)
        XCTAssertEqual(narrator.stopCount, 1)
    }

    func testPlayAfterFinishStartsAgain() {
        let narrator = FakeNarrator()
        let model = StoryPlayerModel(story: story, narrator: narrator)
        model.play()
        narrator.finish()
        narrator.progress = 0
        model.togglePlayback()
        XCTAssertEqual(model.state, .playing)
        XCTAssertEqual(model.progress, 0)
    }
}

final class StoryListenStoreTests: XCTestCase {
    private var container: ModelContainer!
    private var store: LocalMemoryStore!
    private let story = NestStory(id: "ida", title: "Igel Ida", teaser: "t", systemImage: "leaf.fill", paragraphs: ["Hallo."])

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

    func testRecordAndListNewestFirst() throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4))
        try store.recordStoryListen(story, childID: child.id, now: Date(timeIntervalSinceReferenceDate: 100))
        try store.recordStoryListen(story, childID: child.id, now: Date(timeIntervalSinceReferenceDate: 200))

        let listens = try store.storyListens(childID: child.id)
        XCTAssertEqual(listens.count, 2)
        XCTAssertEqual(listens.first?.listenedAt, Date(timeIntervalSinceReferenceDate: 200))
        XCTAssertEqual(listens.first?.storyTitle, "Igel Ida")
    }

    func testListensAreCappedPerChild() throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Ben", age: 6))
        for index in 0..<(LocalMemoryStore.maxStoryListensPerChild + 5) {
            try store.recordStoryListen(story, childID: child.id, now: Date(timeIntervalSinceReferenceDate: Double(index)))
        }
        let listens = try store.storyListens(childID: child.id)
        XCTAssertEqual(listens.count, LocalMemoryStore.maxStoryListensPerChild)
        XCTAssertEqual(listens.last?.listenedAt, Date(timeIntervalSinceReferenceDate: 5))
    }

    func testDeletingProfileRemovesItsListens() throws {
        let mia = try store.addProfile(from: ChildProfileDraft(name: "Mia", age: 4))
        let ben = try store.addProfile(from: ChildProfileDraft(name: "Ben", age: 6))
        try store.recordStoryListen(story, childID: mia.id)
        try store.recordStoryListen(story, childID: ben.id)

        try store.delete(mia)
        XCTAssertEqual(try store.storyListens().map(\.childID), [ben.id])
    }

    func testRemoveClearAndDeleteAll() throws {
        let child = try store.addProfile(from: ChildProfileDraft(name: "Lotta", age: 3))
        let first = try store.recordStoryListen(story, childID: child.id)
        try store.recordStoryListen(story, childID: child.id)

        try store.removeStoryListen(first)
        XCTAssertEqual(try store.storyListens().count, 1)

        try store.clearStoryListens()
        XCTAssertTrue(try store.storyListens().isEmpty)

        try store.recordStoryListen(story, childID: child.id)
        try store.deleteAllData()
        XCTAssertTrue(try store.storyListens().isEmpty)
    }
}
