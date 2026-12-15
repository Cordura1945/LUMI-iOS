import Foundation
import Observation

/// Zustand des Geschichten-Players: bereit → läuft ⇄ pausiert → zu Ende.
@MainActor
@Observable
final class StoryPlayerModel {
    enum State: Equatable {
        case ready
        case playing
        case paused
        case finished
    }

    let story: NestStory
    private(set) var state: State = .ready
    /// Fortschritt von 0 bis 1
    private(set) var progress: Double = 0

    /// Wird beim ersten Abspielen aufgerufen (Eintrag „Zuletzt gehört“).
    @ObservationIgnored var onFirstPlay: ((NestStory) -> Void)?

    @ObservationIgnored private let narrator: StoryNarrator
    @ObservationIgnored private var didReportFirstPlay = false
    @ObservationIgnored private var progressTask: Task<Void, Never>?

    /// Ab diesem Fortschritt gilt ein Stopp der Datei als Ende, nicht als Unterbrechung.
    private static let endThreshold = 0.995

    init(story: NestStory, narrator: StoryNarrator) {
        self.story = story
        self.narrator = narrator
        narrator.onFinish = { [weak self] in
            self?.handleFinish()
        }
    }

    var source: StoryNarrationSource {
        narrator.source
    }

    var isPlaying: Bool {
        state == .playing
    }

    /// Restzeit in ganzen Minuten (aufgerundet)
    var remainingMinutes: Int {
        let remaining = max(0, (1 - progress) * narrator.duration)
        return Int((remaining / 60).rounded(.up))
    }

    // MARK: - Steuerung

    func togglePlayback() {
        switch state {
        case .playing:
            pause()
        case .ready, .paused, .finished:
            play()
        }
    }

    func play() {
        guard state != .playing else { return }
        if state == .finished {
            progress = 0
        }
        narrator.play()
        state = .playing
        if !didReportFirstPlay {
            didReportFirstPlay = true
            onFirstPlay?(story)
        }
        startProgressUpdates()
    }

    func pause() {
        guard state == .playing else { return }
        narrator.pause()
        state = .paused
        refreshProgress()
        stopProgressUpdates()
    }

    func stepBack() {
        guard state == .playing || state == .paused else { return }
        narrator.stepBack()
        refreshProgress()
    }

    /// Beendet die Wiedergabe beim Verlassen des Screens.
    func stop() {
        stopProgressUpdates()
        narrator.stop()
        if state != .finished {
            state = .ready
            progress = 0
        }
    }

    /// Holt den Fortschritt vom Sprecher. Erkennt auch Unterbrechungen von außen (z. B. ein Anruf).
    func refreshProgress() {
        progress = min(1, max(0, narrator.progress))
        if state == .playing, !narrator.isPlaying, progress < Self.endThreshold {
            narrator.pause()
            state = .paused
            stopProgressUpdates()
        }
    }

    /// Nur für Vorschauen und CI-Screenshots: zeigt sofort den Gute-Nacht-Zustand.
    func showFinishedState() {
        handleFinish()
    }

    // MARK: - Intern

    private func handleFinish() {
        stopProgressUpdates()
        progress = 1
        state = .finished
    }

    private func startProgressUpdates() {
        progressTask?.cancel()
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self else { return }
                self.refreshProgress()
            }
        }
    }

    private func stopProgressUpdates() {
        progressTask?.cancel()
        progressTask = nil
    }
}
