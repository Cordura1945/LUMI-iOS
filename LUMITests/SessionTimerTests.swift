import XCTest
@testable import LUMI

final class SessionTimerTests: XCTestCase {
    func testFarewellAt1330AndEndAt15Minutes() {
        let policy = SessionTimerPolicy(remainingDailySeconds: 3_600)
        XCTAssertEqual(policy.hardLimit, 900)
        XCTAssertEqual(policy.action(elapsed: 809, silence: 0, closingFor: nil), .none)
        XCTAssertEqual(policy.action(elapsed: 810, silence: 0, closingFor: nil), .beginFarewell(.timeLimit))
        XCTAssertEqual(policy.action(elapsed: 900, silence: 0, closingFor: 10), .endNow(.timeLimit))
    }

    func testSilenceFarewellAfterTwoMinutes() {
        let policy = SessionTimerPolicy(remainingDailySeconds: 3_600)
        XCTAssertEqual(policy.action(elapsed: 200, silence: 119, closingFor: nil), .none)
        XCTAssertEqual(policy.action(elapsed: 200, silence: 120, closingFor: nil), .beginFarewell(.silence))
    }

    func testClosingGracePeriodEndsConversation() {
        let policy = SessionTimerPolicy(remainingDailySeconds: 3_600)
        XCTAssertEqual(policy.action(elapsed: 300, silence: 0, closingFor: 24), .none)
        XCTAssertEqual(policy.action(elapsed: 300, silence: 0, closingFor: 25), .endNow(.goodnight))
    }

    func testDailyLimitShortensConversation() {
        let remaining = SessionTimerPolicy.remainingDailySeconds(limitMinutes: 30, usedSeconds: 25 * 60)
        XCTAssertEqual(remaining, 300)
        let policy = SessionTimerPolicy(remainingDailySeconds: remaining)
        XCTAssertEqual(policy.hardLimit, 300)
        XCTAssertEqual(policy.farewellStartsAt, 210)
        XCTAssertFalse(SessionTimerPolicy.canStartConversation(remainingDailySeconds: 59))
        XCTAssertTrue(SessionTimerPolicy.canStartConversation(remainingDailySeconds: 60))
        XCTAssertEqual(SessionTimerPolicy.remainingDailySeconds(limitMinutes: 10, usedSeconds: 2_000), 0)
    }

    @MainActor
    func testManagerReportsEachActionOnce() {
        var current = Date(timeIntervalSince1970: 0)
        let manager = SessionTimerManager(now: { current })
        var actions: [SessionTimerPolicy.Action] = []
        manager.onAction = { actions.append($0) }
        manager.start(policy: SessionTimerPolicy(remainingDailySeconds: 900))

        current = Date(timeIntervalSince1970: 121)
        manager.tick()
        current = Date(timeIntervalSince1970: 125)
        manager.tick()
        XCTAssertEqual(actions, [.beginFarewell(.silence)])

        current = Date(timeIntervalSince1970: 147)
        manager.tick()
        XCTAssertEqual(actions, [.beginFarewell(.silence), .endNow(.goodnight)])
        XCTAssertFalse(manager.isRunning)
    }

    @MainActor
    func testActivityResetsSilence() {
        var current = Date(timeIntervalSince1970: 0)
        let manager = SessionTimerManager(now: { current })
        var actions: [SessionTimerPolicy.Action] = []
        manager.onAction = { actions.append($0) }
        manager.start(policy: SessionTimerPolicy(remainingDailySeconds: 900))

        current = Date(timeIntervalSince1970: 100)
        manager.noteActivity()
        current = Date(timeIntervalSince1970: 200)
        manager.tick()
        XCTAssertTrue(actions.isEmpty)
        manager.stop()
    }
}
