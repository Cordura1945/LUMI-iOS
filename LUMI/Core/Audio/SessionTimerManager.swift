import Foundation
import Observation

/// Regeln für die Gesprächszeit (reine Logik, ohne Uhr – dadurch testbar).
///
/// - höchstens 15 Minuten pro Gespräch, ab 13:30 leitet Lumi die Verabschiedung ein
/// - nach 2 Minuten Stille verabschiedet sich Lumi leise
/// - das Tageslimit der Eltern verkürzt das Gespräch, wenn weniger Zeit übrig ist
/// - nach Beginn der Verabschiedung bleiben höchstens 25 Sekunden, dann wird aufgelegt
struct SessionTimerPolicy: Equatable {
    static let maxSessionDuration: TimeInterval = 15 * 60
    static let farewellLeadTime: TimeInterval = 90
    static let silenceTimeout: TimeInterval = 120
    static let closingGracePeriod: TimeInterval = 25
    /// Unter dieser Restzeit startet kein neues Gespräch mehr.
    static let minimumStartTime: TimeInterval = 60

    enum FarewellReason: Equatable {
        case timeLimit
        case silence
    }

    enum Action: Equatable {
        case none
        case beginFarewell(FarewellReason)
        case endNow(ConversationEndReason)
    }

    /// Tatsächliche Höchstdauer dieses Gesprächs
    let hardLimit: TimeInterval

    init(remainingDailySeconds: TimeInterval) {
        hardLimit = max(0, min(Self.maxSessionDuration, remainingDailySeconds))
    }

    var farewellStartsAt: TimeInterval {
        max(0, hardLimit - Self.farewellLeadTime)
    }

    /// - Parameters:
    ///   - elapsed: Sekunden seit Gesprächsbeginn
    ///   - silence: Sekunden seit der letzten Äußerung oder Berührung des Kindes
    ///   - closingFor: Sekunden seit Beginn der Verabschiedung, `nil` wenn sie noch nicht begonnen hat
    func action(elapsed: TimeInterval, silence: TimeInterval, closingFor: TimeInterval?) -> Action {
        if elapsed >= hardLimit {
            return .endNow(.timeLimit)
        }
        if let closingFor {
            return closingFor >= Self.closingGracePeriod ? .endNow(.goodnight) : .none
        }
        if silence >= Self.silenceTimeout {
            return .beginFarewell(.silence)
        }
        if elapsed >= farewellStartsAt {
            return .beginFarewell(.timeLimit)
        }
        return .none
    }

    /// Verbleibende Sekunden des Tageslimits.
    static func remainingDailySeconds(limitMinutes: Int, usedSeconds: TimeInterval) -> TimeInterval {
        max(0, TimeInterval(limitMinutes) * 60 - usedSeconds)
    }

    static func canStartConversation(remainingDailySeconds: TimeInterval) -> Bool {
        remainingDailySeconds >= minimumStartTime
    }
}

/// Uhr des Live-Gesprächs: tickt jede Sekunde und meldet, wann Lumi sich verabschieden oder auflegen soll.
@MainActor
@Observable
final class SessionTimerManager {
    private(set) var elapsed: TimeInterval = 0
    private(set) var isRunning = false

    /// Wird bei jeder fälligen Aktion genau einmal aufgerufen.
    @ObservationIgnored var onAction: ((SessionTimerPolicy.Action) -> Void)?
    /// Jede Sekunde, z. B. zum Mitschreiben der Dauer.
    @ObservationIgnored var onTick: ((TimeInterval) -> Void)?

    @ObservationIgnored private var policy = SessionTimerPolicy(remainingDailySeconds: SessionTimerPolicy.maxSessionDuration)
    @ObservationIgnored private var startedAt = Date()
    @ObservationIgnored private var lastActivityAt = Date()
    @ObservationIgnored private var closingStartedAt: Date?
    @ObservationIgnored private var farewellAnnounced = false
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    private let now: () -> Date

    init(now: @escaping () -> Date = { Date() }) {
        self.now = now
    }

    func start(policy: SessionTimerPolicy) {
        stop()
        self.policy = policy
        startedAt = now()
        lastActivityAt = startedAt
        closingStartedAt = nil
        farewellAnnounced = false
        elapsed = 0
        isRunning = true
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.tick()
            }
        }
    }

    func stop() {
        tickTask?.cancel()
        tickTask = nil
        isRunning = false
    }

    /// Das Kind hat gesprochen oder etwas angetippt.
    func noteActivity() {
        lastActivityAt = now()
    }

    /// Verabschiedung läuft (z. B. nach `trigger_goodnight`): ab jetzt gilt die Schonfrist.
    func beginClosing() {
        farewellAnnounced = true
        if closingStartedAt == nil {
            closingStartedAt = now()
        }
    }

    /// Ein Tick; öffentlich, damit Tests ohne Warten prüfen können.
    func tick() {
        guard isRunning else { return }
        let current = now()
        elapsed = current.timeIntervalSince(startedAt)
        onTick?(elapsed)

        let action = policy.action(
            elapsed: elapsed,
            silence: current.timeIntervalSince(lastActivityAt),
            closingFor: closingStartedAt.map { current.timeIntervalSince($0) }
        )
        switch action {
        case .none:
            return
        case .beginFarewell:
            guard !farewellAnnounced else { return }
            farewellAnnounced = true
            closingStartedAt = current
            onAction?(action)
        case .endNow:
            stop()
            onAction?(action)
        }
    }
}
