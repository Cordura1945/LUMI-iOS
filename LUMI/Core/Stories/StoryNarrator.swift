import AVFoundation
import Foundation
import OSLog

/// Woher die Stimme der Geschichte kommt.
enum StoryNarrationSource: Equatable {
    /// Fertige Audiodatei mit Lumis Stimme
    case recordedVoice
    /// Ersatz: Vorlesestimme des iPhones (wenn die Audiodatei fehlt)
    case systemVoice
}

/// Spielt eine Geschichte ab. Zwei Umsetzungen: Audiodatei oder Systemstimme.
@MainActor
protocol StoryNarrator: AnyObject {
    var source: StoryNarrationSource { get }
    /// Fortschritt von 0 bis 1
    var progress: Double { get }
    /// Gesamtlänge in Sekunden (bei der Systemstimme geschätzt)
    var duration: TimeInterval { get }
    var isPlaying: Bool { get }
    var onFinish: (() -> Void)? { get set }

    func play()
    func pause()
    func stop()
    /// Ein Stück zurück (Datei: 15 Sekunden, Systemstimme: Absatzanfang)
    func stepBack()
}

enum StoryNarratorFactory {
    @MainActor
    static func makeNarrator(for story: NestStory, bundle: Bundle = Bundle(for: StoryBundleToken.self)) -> StoryNarrator {
        if let url = story.audioURL(in: bundle), let narrator = FileStoryNarrator(url: url) {
            return narrator
        }
        return SpeechStoryNarrator(story: story)
    }
}

// MARK: - Audiodatei

/// Spielt die fertige Audiodatei mit Lumis Stimme ab.
@MainActor
final class FileStoryNarrator: NSObject, StoryNarrator, AVAudioPlayerDelegate {
    static let stepBackSeconds: TimeInterval = 15

    let source: StoryNarrationSource = .recordedVoice
    var onFinish: (() -> Void)?

    private let player: AVAudioPlayer
    private static let logger = Logger(subsystem: "de.lumi.app", category: "StoryNarrator")

    init?(url: URL) {
        do {
            player = try AVAudioPlayer(contentsOf: url)
        } catch {
            Self.logger.error("Geschichten-Audio nicht lesbar: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        super.init()
        player.delegate = self
        player.prepareToPlay()
    }

    var duration: TimeInterval {
        player.duration
    }

    var progress: Double {
        guard player.duration > 0 else { return 0 }
        return min(1, max(0, player.currentTime / player.duration))
    }

    var isPlaying: Bool {
        player.isPlaying
    }

    func play() {
        player.play()
    }

    func pause() {
        player.pause()
    }

    func stop() {
        player.stop()
        player.currentTime = 0
    }

    func stepBack() {
        player.currentTime = max(0, player.currentTime - Self.stepBackSeconds)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.onFinish?()
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor [weak self] in
            Self.logger.error("Geschichten-Audio fehlerhaft: \(error?.localizedDescription ?? "unbekannt", privacy: .public)")
            self?.onFinish?()
        }
    }
}

// MARK: - Systemstimme (Ersatz)

/// Liest die Geschichte mit der deutschen Vorlesestimme des iPhones vor, Absatz für Absatz.
/// Wird nur genutzt, wenn die Audiodatei fehlt. Funktioniert ebenfalls offline.
@MainActor
final class SpeechStoryNarrator: NSObject, StoryNarrator, AVSpeechSynthesizerDelegate {
    let source: StoryNarrationSource = .systemVoice
    var onFinish: (() -> Void)?

    private let story: NestStory
    private let synthesizer = AVSpeechSynthesizer()
    private let paragraphWordCounts: [Int]
    private let totalWords: Int
    private let voice: AVSpeechSynthesisVoice?

    private var paragraphIndex = 0
    /// Anteil (0…1) des aktuellen Absatzes, der schon gesprochen ist
    private var paragraphFraction = 0.0
    private var currentUtterance: AVSpeechUtterance?
    private var paragraphStartedAt: Date?
    private var isPaused = false

    /// Innerhalb dieser Zeit nach Absatzbeginn springt „zurück“ in den vorigen Absatz.
    private static let previousParagraphThreshold: TimeInterval = 3

    init(story: NestStory) {
        self.story = story
        paragraphWordCounts = story.paragraphs.map { $0.split(whereSeparator: \.isWhitespace).count }
        totalWords = max(1, paragraphWordCounts.reduce(0, +))
        voice = Self.bestGermanVoice()
        super.init()
        synthesizer.delegate = self
    }

    private static func bestGermanVoice() -> AVSpeechSynthesisVoice? {
        let german = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "de-DE" }
        return german.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "de-DE")
    }

    var duration: TimeInterval {
        story.estimatedDuration
    }

    var progress: Double {
        guard paragraphIndex < paragraphWordCounts.count else { return 1 }
        let wordsBefore = paragraphWordCounts.prefix(paragraphIndex).reduce(0, +)
        let current = Double(paragraphWordCounts[paragraphIndex]) * paragraphFraction
        return min(1, (Double(wordsBefore) + current) / Double(totalWords))
    }

    var isPlaying: Bool {
        currentUtterance != nil && !isPaused
    }

    func play() {
        if isPaused, synthesizer.isPaused {
            isPaused = false
            synthesizer.continueSpeaking()
            return
        }
        isPaused = false
        if paragraphIndex >= story.paragraphs.count {
            paragraphIndex = 0
        }
        if currentUtterance == nil {
            speakCurrentParagraph()
        }
    }

    func pause() {
        guard currentUtterance != nil else { return }
        isPaused = true
        if !synthesizer.pauseSpeaking(at: .word) {
            // Pausieren nicht möglich (z. B. zwischen zwei Absätzen): später den Absatz neu beginnen.
            cancelCurrentUtterance()
        }
    }

    func stop() {
        cancelCurrentUtterance()
        isPaused = false
        paragraphIndex = 0
        paragraphFraction = 0
    }

    func stepBack() {
        let wasPaused = isPaused || currentUtterance == nil
        let startedRecently = paragraphStartedAt.map { Date().timeIntervalSince($0) < Self.previousParagraphThreshold } ?? true
        if (startedRecently || paragraphFraction < 0.05), paragraphIndex > 0 {
            paragraphIndex -= 1
        }
        paragraphIndex = min(paragraphIndex, story.paragraphs.count - 1)
        cancelCurrentUtterance()
        paragraphFraction = 0
        if !wasPaused {
            speakCurrentParagraph()
        }
    }

    private func cancelCurrentUtterance() {
        currentUtterance = nil
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func speakCurrentParagraph() {
        guard paragraphIndex < story.paragraphs.count else { return }
        let utterance = AVSpeechUtterance(string: story.paragraphs[paragraphIndex])
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.82
        utterance.pitchMultiplier = 1.08
        utterance.volume = 0.9
        utterance.postUtteranceDelay = NestStory.paragraphPauseSeconds
        currentUtterance = utterance
        paragraphFraction = 0
        paragraphStartedAt = Date()
        synthesizer.speak(utterance)
    }

    private func handleFinished(_ utterance: AVSpeechUtterance) {
        guard utterance === currentUtterance else { return }
        currentUtterance = nil
        paragraphFraction = 0
        paragraphIndex += 1
        if paragraphIndex < story.paragraphs.count {
            if !isPaused {
                speakCurrentParagraph()
            }
        } else {
            onFinish?()
        }
    }

    private func handleProgress(_ utterance: AVSpeechUtterance, location: Int) {
        guard utterance === currentUtterance else { return }
        let length = max(1, (utterance.speechString as NSString).length)
        paragraphFraction = min(1, Double(location) / Double(length))
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor [weak self] in
            self?.handleFinished(utterance)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let location = characterRange.location
        Task { @MainActor [weak self] in
            self?.handleProgress(utterance, location: location)
        }
    }
}
