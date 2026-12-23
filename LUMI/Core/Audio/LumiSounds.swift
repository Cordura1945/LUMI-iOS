import AVFoundation

/// Kleine Klänge und Geräusche (`klang_*.m4a`, erzeugt von tools/klaenge). Leise, und der Stummschalter gilt.
@MainActor
final class LumiSounds {
    static let shared = LumiSounds()

    enum Sound: String, CaseIterable {
        case ton1, ton2, ton3, ton4, ton5, ton6, ton7, ton8
        case glitzer, schellen, plopp, klopf, papier, rascheln, maus, platsch, wusch, knarren
        case waldBach = "wald_bach", waldWind = "wald_wind", waldFrosch = "wald_frosch", waldSpecht = "wald_specht"
        case waldRegen = "wald_regen", waldKuckuck = "wald_kuckuck", waldGrille = "wald_grille"

        static let scale: [Sound] = [.ton1, .ton2, .ton3, .ton4, .ton5, .ton6, .ton7, .ton8]
    }

    static func url(for sound: Sound, in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: "klang_\(sound.rawValue)", withExtension: "m4a")
    }

    /// Mehrere dürfen sich überlagern (Töne klingen aus), mehr als acht nie.
    private var playing: [AVAudioPlayer] = []

    func play(_ sound: Sound, volume: Float = 0.8) {
        playing.removeAll { !$0.isPlaying }
        guard playing.count < 8, let url = Self.url(for: sound), let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.volume = volume
        player.play()
        playing.append(player)
    }

    func playRandomNote(volume: Float = 0.7) {
        play(Sound.scale.randomElement() ?? .ton1, volume: volume)
    }

    func stopAll() {
        playing.forEach { $0.stop() }
        playing.removeAll()
    }
}
