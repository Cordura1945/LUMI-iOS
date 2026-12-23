import AVFoundation
import Observation
import OSLog
import SwiftUI
import UIKit

/// Lumis Startfilm: Sie kommt aus der Ferne geflogen, schwebt vor ihrem Schriftzug und verschwindet im leuchtenden
/// Fenster ihres Baumhauses. Drinnen übernimmt die echte 3D-Lumi (siehe `IntroView`), die währenddessen lädt.
/// Nur beim Kaltstart, antippen überspringt. Der Ton respektiert den Stummschalter.
/// Film und Melodie entstehen in `tools/intro`.
@MainActor
@Observable
final class LumiOpening {
    enum Phase: Equatable {
        case playing
        /// Der Film ist zu Ende oder übersprungen: warmes Fensterlicht, bis die 3D-Lumi bereit ist
        case waiting
        /// Das Baumhaus erscheint
        case revealing
    }

    private(set) var phase: Phase = .playing
    let player: AVPlayer
    @ObservationIgnored private var music: AVAudioPlayer?
    @ObservationIgnored private var endTask: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false

    static let musicName = "LumiStartMelodie"
    /// Länge des Films. Sollte er hängen bleiben, geht es danach trotzdem weiter.
    static let filmSeconds: TimeInterval = 9.2
    /// So lange blendet das Baumhaus auf.
    static let revealSeconds: TimeInterval = 0.9
    private static let logger = Logger(subsystem: "de.lumi.app", category: "Opening")

    static func filmName(daytime: Bool) -> String { daytime ? "LumiStartTag" : "LumiStartNacht" }

    /// `nil`, wenn der Film fehlt oder das Kind „Bewegung reduzieren“ braucht: Dann schläft Lumi beim Start wie bisher.
    init?(daytime: Bool, reduceMotion: Bool = UIAccessibility.isReduceMotionEnabled, bundle: Bundle = .main) {
        guard !reduceMotion, let film = bundle.url(forResource: Self.filmName(daytime: daytime), withExtension: "mp4") else { return nil }
        player = AVPlayer(url: film)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        if let url = bundle.url(forResource: Self.musicName, withExtension: "m4a") {
            music = try? AVAudioPlayer(contentsOf: url)
            music?.prepareToPlay()
        }
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        player.play()
        if music?.play() != true {
            Self.logger.notice("Startmelodie nicht abspielbar")
        }
        endTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.filmSeconds))
            guard !Task.isCancelled else { return }
            self?.finishFilm()
        }
    }

    /// Das Kind tippt, oder die App geht in den Hintergrund.
    func skip() {
        guard phase == .playing else { return }
        music?.setVolume(0, fadeDuration: 0.8)
        finishFilm()
    }

    private func finishFilm() {
        guard phase == .playing else { return }
        endTask?.cancel()
        phase = .waiting
    }

    func reveal() {
        guard phase == .waiting else { return }
        phase = .revealing
    }

    /// Bevor Lumi spricht oder zuhört, ist die Melodie zu Ende.
    func fadeOutMusic() {
        music?.setVolume(0, fadeDuration: 0.4)
    }
}

/// Der Film über den ganzen Bildschirm.
struct LumiOpeningView: View {
    let opening: LumiOpening
    let daytime: Bool

    /// Farbe des letzten Filmbilds (Licht aus dem Fenster)
    private var windowLight: Color {
        daytime ? Color(red: 250 / 255, green: 226 / 255, blue: 176 / 255) : Color(red: 246 / 255, green: 196 / 255, blue: 112 / 255)
    }

    var body: some View {
        ZStack {
            Color("StartNacht")
            LumiVideoView(player: opening.player)
            windowLight
                .opacity(opening.phase == .playing ? 0 : 1)
                .animation(.easeInOut(duration: 0.45), value: opening.phase)
        }
        .ignoresSafeArea()
        .opacity(opening.phase == .revealing ? 0 : 1)
        .animation(.easeInOut(duration: LumiOpening.revealSeconds), value: opening.phase)
        .contentShape(Rectangle())
        .onTapGesture { opening.skip() }
        .allowsHitTesting(opening.phase != .revealing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lumi kommt nach Hause geflogen.")
        .accessibilityHint("Doppelt tippen zum Überspringen.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { opening.skip() }
    }
}
