import AVFoundation
import Foundation

/// Spielt Lumis Originalaufnahmen nacheinander ab und meldet ihren Pegel für den Schnabel.
/// Der erste Satz ist vorbereitet, sobald er eingereiht wird, und beginnt ohne hörbare Verzögerung.
@MainActor
final class LumiVoicePlayer: NSObject, AVAudioPlayerDelegate {
    var onStart: (() -> Void)?
    /// Alle eingereihten Sätze sind zu Ende.
    var onEmpty: (() -> Void)?
    var onLevel: ((Double) -> Void)?

    static let levelsPerSecond: Double = 30
    /// Pause zwischen zwei Sätzen (Märchen)
    static let gapSeconds: TimeInterval = 0.35

    private var queue: [AVAudioPlayer] = []
    private var current: AVAudioPlayer?
    private var meter: Task<Void, Never>?
    private var gap: Task<Void, Never>?
    private let rate: Float

    /// - Parameter speechRate: Sprechtempo der Eltern. Die Aufnahmen entsprechen dem Standardtempo.
    init(speechRate: Double) {
        let factor = speechRate / ParentSettingsLimits.defaultSpeechRate
        rate = abs(factor - 1) < 0.02 ? 1 : Float(min(max(factor, 0.8), 1.3))
    }

    var isEmpty: Bool { current == nil && queue.isEmpty }

    /// `false`, wenn sich die Aufnahme nicht öffnen lässt.
    func enqueue(_ url: URL) -> Bool {
        guard let player = try? AVAudioPlayer(contentsOf: url) else { return false }
        player.delegate = self
        player.isMeteringEnabled = true
        if rate != 1 {
            player.enableRate = true
            player.rate = rate
        }
        player.prepareToPlay()
        queue.append(player)
        if current == nil, gap == nil { playNext(isFirst: true) }
        return true
    }

    func stop() {
        gap?.cancel()
        gap = nil
        meter?.cancel()
        meter = nil
        queue.removeAll()
        current?.delegate = nil
        current?.stop()
        if current != nil { onLevel?(0) }
        current = nil
    }

    private func playNext(isFirst: Bool) {
        guard !queue.isEmpty else {
            onLevel?(0)
            onEmpty?()
            return
        }
        let player = queue.removeFirst()
        current = player
        guard player.play() else {
            current = nil
            playNext(isFirst: isFirst)
            return
        }
        if isFirst { onStart?() }
        meter?.cancel()
        meter = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let current = self.current else { return }
                current.updateMeters()
                self.onLevel?(Self.level(decibels: current.averagePower(forChannel: 0)))
                try? await Task.sleep(for: .seconds(1 / Self.levelsPerSecond))
            }
        }
    }

    /// −42 dB und leiser: Schnabel zu; −12 dB: weit offen
    static func level(decibels: Float) -> Double {
        guard decibels.isFinite else { return 0 }
        return Double(min(max((decibels + 42) / 30, 0), 1))
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let id = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.finished(id) }
    }

    private func finished(_ id: ObjectIdentifier) {
        guard let current, ObjectIdentifier(current) == id else { return }
        meter?.cancel()
        self.current = nil
        onLevel?(0)
        guard !queue.isEmpty else {
            onEmpty?()
            return
        }
        gap = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.gapSeconds))
            guard !Task.isCancelled, let self else { return }
            self.gap = nil
            self.playNext(isFirst: false)
        }
    }
}
