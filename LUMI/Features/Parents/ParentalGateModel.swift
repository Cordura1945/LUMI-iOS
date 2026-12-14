import Foundation
import Observation

/// Rechenaufgabe vor dem Elternbereich (z. B. 27 + 48 oder 7 × 14).
/// Für Kinder von 2 bis 7 Jahren nicht zufällig lösbar.
struct ParentalGateChallenge: Equatable {
    enum Operation: Equatable {
        case addition
        case multiplication

        var symbol: String {
            switch self {
            case .addition: "+"
            case .multiplication: "×"
            }
        }

        var spokenWord: String {
            switch self {
            case .addition: "plus"
            case .multiplication: "mal"
            }
        }
    }

    static let additionOperands: ClosedRange<Int> = 12...49
    static let multiplicationFactors: ClosedRange<Int> = 3...9
    static let multiplicationOperands: ClosedRange<Int> = 12...19

    let lhs: Int
    let rhs: Int
    let operation: Operation

    var answer: Int {
        switch operation {
        case .addition: lhs + rhs
        case .multiplication: lhs * rhs
        }
    }

    var question: String {
        "\(lhs) \(operation.symbol) \(rhs)"
    }

    var spokenQuestion: String {
        "Wie viel ist \(lhs) \(operation.spokenWord) \(rhs)?"
    }

    static func random<Generator: RandomNumberGenerator>(using generator: inout Generator) -> ParentalGateChallenge {
        if Bool.random(using: &generator) {
            return ParentalGateChallenge(
                lhs: Int.random(in: additionOperands, using: &generator),
                rhs: Int.random(in: additionOperands, using: &generator),
                operation: .addition
            )
        }
        return ParentalGateChallenge(
            lhs: Int.random(in: multiplicationFactors, using: &generator),
            rhs: Int.random(in: multiplicationOperands, using: &generator),
            operation: .multiplication
        )
    }

    /// Neue Zufallsaufgabe, die sich garantiert von der vorherigen unterscheidet.
    static func next(after previous: ParentalGateChallenge?) -> ParentalGateChallenge {
        var generator = SystemRandomNumberGenerator()
        var candidate = random(using: &generator)
        while candidate == previous {
            candidate = random(using: &generator)
        }
        return candidate
    }
}

/// Zustand der Eltern-Sperre: Eingabe, Fehlversuche und kurze Sperrzeit.
/// Nach jedem Fehlversuch kommt eine neue Aufgabe, nach 3 Fehlversuchen 30 s Pause.
@Observable
final class ParentalGateModel {
    enum Feedback: Equatable {
        case none
        case wrong(remainingAttempts: Int)
        case locked
    }

    enum SubmitResult: Equatable {
        case solved
        case wrong
        case locked
        case empty
    }

    static let maxAttempts = 3
    static let lockDuration: TimeInterval = 30
    static let maxInputDigits = 3

    private(set) var challenge: ParentalGateChallenge
    private(set) var input = ""
    private(set) var failedAttempts = 0
    private(set) var lockedUntil: Date?
    private(set) var feedback: Feedback = .none

    @ObservationIgnored private let makeChallenge: (ParentalGateChallenge?) -> ParentalGateChallenge

    init(makeChallenge: @escaping (ParentalGateChallenge?) -> ParentalGateChallenge = ParentalGateChallenge.next(after:)) {
        self.makeChallenge = makeChallenge
        self.challenge = makeChallenge(nil)
    }

    func isLocked(at now: Date = .now) -> Bool {
        guard let lockedUntil else { return false }
        return now < lockedUntil
    }

    func remainingLockSeconds(at now: Date = .now) -> Int {
        guard let lockedUntil else { return 0 }
        return max(0, Int(lockedUntil.timeIntervalSince(now).rounded(.up)))
    }

    func append(digit: Int, now: Date = .now) {
        clearExpiredLock(now: now)
        guard !isLocked(at: now), (0...9).contains(digit), input.count < Self.maxInputDigits else { return }
        if input == "0" {
            input = ""
        }
        input.append(String(digit))
        if case .wrong = feedback {
            feedback = .none
        }
    }

    func deleteLast() {
        guard !input.isEmpty else { return }
        input.removeLast()
    }

    @discardableResult
    func submit(now: Date = .now) -> SubmitResult {
        clearExpiredLock(now: now)
        if isLocked(at: now) {
            return .locked
        }
        guard let value = Int(input) else {
            return .empty
        }
        input = ""
        if value == challenge.answer {
            failedAttempts = 0
            feedback = .none
            return .solved
        }
        failedAttempts += 1
        challenge = makeChallenge(challenge)
        if failedAttempts >= Self.maxAttempts {
            failedAttempts = 0
            lockedUntil = now.addingTimeInterval(Self.lockDuration)
            feedback = .locked
            return .locked
        }
        feedback = .wrong(remainingAttempts: Self.maxAttempts - failedAttempts)
        return .wrong
    }

    private func clearExpiredLock(now: Date) {
        if let lockedUntil, now >= lockedUntil {
            self.lockedUntil = nil
            feedback = .none
        }
    }
}
