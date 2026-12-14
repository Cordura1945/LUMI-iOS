import XCTest
@testable import LUMI

final class ParentalGateTests: XCTestCase {
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    private let fixedStart = Date(timeIntervalSinceReferenceDate: 1_000_000)

    /// Liefert nacheinander feste Aufgaben, damit Tests reproduzierbar sind.
    private func makeModel(_ challenges: [ParentalGateChallenge]) -> ParentalGateModel {
        var remaining = challenges
        return ParentalGateModel { _ in
            remaining.count > 1 ? remaining.removeFirst() : remaining[0]
        }
    }

    private func enter(_ number: Int, into model: ParentalGateModel, now: Date) {
        for character in String(number) {
            if let digit = character.wholeNumberValue {
                model.append(digit: digit, now: now)
            }
        }
    }

    func testRandomChallengesStayInChildProofRanges() {
        var generator = SeededGenerator(state: 42)
        var sawAddition = false
        var sawMultiplication = false
        for _ in 0..<500 {
            let challenge = ParentalGateChallenge.random(using: &generator)
            switch challenge.operation {
            case .addition:
                sawAddition = true
                XCTAssertTrue(ParentalGateChallenge.additionOperands.contains(challenge.lhs))
                XCTAssertTrue(ParentalGateChallenge.additionOperands.contains(challenge.rhs))
                XCTAssertEqual(challenge.answer, challenge.lhs + challenge.rhs)
            case .multiplication:
                sawMultiplication = true
                XCTAssertTrue(ParentalGateChallenge.multiplicationFactors.contains(challenge.lhs))
                XCTAssertTrue(ParentalGateChallenge.multiplicationOperands.contains(challenge.rhs))
                XCTAssertEqual(challenge.answer, challenge.lhs * challenge.rhs)
            }
            XCTAssertGreaterThanOrEqual(challenge.answer, 24)
            XCTAssertLessThanOrEqual(challenge.answer, 999)
        }
        XCTAssertTrue(sawAddition)
        XCTAssertTrue(sawMultiplication)
    }

    func testNextChallengeDiffersFromPrevious() {
        let previous = ParentalGateChallenge(lhs: 14, rhs: 29, operation: .addition)
        for _ in 0..<200 {
            XCTAssertNotEqual(ParentalGateChallenge.next(after: previous), previous)
        }
    }

    func testCorrectAnswerSolvesGate() {
        let model = makeModel([ParentalGateChallenge(lhs: 14, rhs: 29, operation: .addition)])
        enter(43, into: model, now: fixedStart)
        XCTAssertEqual(model.input, "43")
        XCTAssertEqual(model.submit(now: fixedStart), .solved)
        XCTAssertEqual(model.feedback, .none)
    }

    func testEmptyInputIsIgnored() {
        let model = makeModel([ParentalGateChallenge(lhs: 7, rhs: 13, operation: .multiplication)])
        XCTAssertEqual(model.submit(now: fixedStart), .empty)
        XCTAssertEqual(model.failedAttempts, 0)
    }

    func testWrongAnswerShowsNewChallenge() {
        let first = ParentalGateChallenge(lhs: 14, rhs: 29, operation: .addition)
        let second = ParentalGateChallenge(lhs: 7, rhs: 13, operation: .multiplication)
        let model = makeModel([first, second])
        enter(10, into: model, now: fixedStart)
        XCTAssertEqual(model.submit(now: fixedStart), .wrong)
        XCTAssertEqual(model.challenge, second)
        XCTAssertEqual(model.input, "")
        XCTAssertEqual(model.feedback, .wrong(remainingAttempts: 2))
    }

    func testThreeWrongAnswersLockForThirtySeconds() {
        let challenge = ParentalGateChallenge(lhs: 14, rhs: 29, operation: .addition)
        let model = makeModel([challenge])
        for _ in 0..<2 {
            enter(1, into: model, now: fixedStart)
            XCTAssertEqual(model.submit(now: fixedStart), .wrong)
        }
        enter(1, into: model, now: fixedStart)
        XCTAssertEqual(model.submit(now: fixedStart), .locked)
        XCTAssertTrue(model.isLocked(at: fixedStart.addingTimeInterval(29)))
        XCTAssertEqual(model.remainingLockSeconds(at: fixedStart.addingTimeInterval(10)), 20)

        // Während der Sperre wird keine Eingabe angenommen.
        enter(43, into: model, now: fixedStart.addingTimeInterval(5))
        XCTAssertEqual(model.input, "")
        XCTAssertEqual(model.submit(now: fixedStart.addingTimeInterval(5)), .locked)

        // Nach 30 Sekunden geht es weiter.
        let later = fixedStart.addingTimeInterval(ParentalGateModel.lockDuration)
        XCTAssertFalse(model.isLocked(at: later))
        enter(43, into: model, now: later)
        XCTAssertEqual(model.submit(now: later), .solved)
    }

    func testInputIsLimitedToThreeDigits() {
        let model = makeModel([ParentalGateChallenge(lhs: 9, rhs: 19, operation: .multiplication)])
        enter(1714, into: model, now: fixedStart)
        XCTAssertEqual(model.input, "171")
        model.deleteLast()
        XCTAssertEqual(model.input, "17")
    }
}
