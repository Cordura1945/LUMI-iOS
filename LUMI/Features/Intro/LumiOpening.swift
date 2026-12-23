import AVFoundation
import Observation
import OSLog
import SwiftUI
import UIKit

/// Lumis Startfilm: Sie kommt aus der Ferne geflogen, schwebt vor ihrem Schriftzug und verschwindet im leuchtenden
/// Fenster ihres Baumhauses. Drinnen übernimmt die echte 3D-Lumi (siehe `IntroView`), die währenddessen lädt.
/// Nur beim Kaltstart, antippen überspringt. Der Ton respektiert den Stummschalter.
/// Film und Melodie entstehen in `tools/intro`.
///
/// Beim allerersten Start (und solange kein Kind angelegt ist) stellt Lumi sich vor, danach begrüßt sie das Kind mit Namen.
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
    private(set) var wasSkipped = false
    let daytime: Bool
    /// Lumi stellt sich vor (längerer Film)
    let introduces: Bool
    /// Vorname des Kindes, bleibt auf dem Gerät
    let childName: String?
    let player: AVPlayer
    @ObservationIgnored private var music: AVAudioPlayer?
    @ObservationIgnored private let voice = LumiVoicePlayer(speechRate: ParentSettingsLimits.defaultSpeechRate)
    @ObservationIgnored private var voiceTask: Task<Void, Never>?
    @ObservationIgnored private var endTask: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false

    /// Länge des Films. Sollte er hängen bleiben, geht es danach trotzdem weiter.
    static func filmSeconds(introduces: Bool) -> TimeInterval { introduces ? 12.2 : 9.2 }
    /// Dann ist Lumi groß im Bild und ihr Schnabel bewegt sich (passend zu tools/intro/film.py).
    static let voiceSeconds: TimeInterval = 4.2
    private static let musicVolumeWhileSpeaking: Float = 0.45
    /// So lange blendet das Baumhaus auf.
    static let revealSeconds: TimeInterval = 0.9
    private static let logger = Logger(subsystem: "de.lumi.app", category: "Opening")

    static func filmName(daytime: Bool, introduces: Bool, season: LumiSeason = .winter) -> String {
        (daytime ? "LumiStartTag" : "LumiStartNacht") + (introduces ? "Vorstellung" : "") + (season == .weihnachten ? "Weihnachten" : "")
    }

    static func musicName(introduces: Bool) -> String { introduces ? "LumiStartMelodieLang" : "LumiStartMelodie" }

    /// Was Lumi im Film sagt
    static func filmSentence(introduces: Bool, childName: String?) -> String {
        introduces ? LumiScript.bundled.topicSentence("name") ?? LumiNames.bundled.ohneNamen : LumiNames.bundled.hello(childName)
    }

    /// `nil`, wenn der Film fehlt oder das Kind „Bewegung reduzieren“ braucht: Dann schläft Lumi beim Start wie bisher.
    init?(
        daytime: Bool,
        introduces: Bool,
        childName: String?,
        season: LumiSeason = .today,
        reduceMotion: Bool = UIAccessibility.isReduceMotionEnabled,
        bundle: Bundle = .main
    ) {
        guard !reduceMotion,
              let film = bundle.url(forResource: Self.filmName(daytime: daytime, introduces: introduces, season: season), withExtension: "mp4")
                ?? bundle.url(forResource: Self.filmName(daytime: daytime, introduces: introduces), withExtension: "mp4")
        else { return nil }
        self.daytime = daytime
        self.introduces = introduces
        self.childName = childName
        player = AVPlayer(url: film)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        if let url = bundle.url(forResource: Self.musicName(introduces: introduces), withExtension: "m4a") {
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
        voiceTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.voiceSeconds))
            guard !Task.isCancelled else { return }
            self?.speak()
        }
        let seconds = Self.filmSeconds(introduces: introduces)
        endTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.finishFilm()
        }
    }

    /// Das Kind tippt, oder die App geht in den Hintergrund.
    func skip() {
        guard phase == .playing else { return }
        wasSkipped = true
        voiceTask?.cancel()
        voice.stop()
        music?.setVolume(0, fadeDuration: 0.8)
        finishFilm()
    }

    private func speak() {
        guard let url = LumiScript.recording(for: Self.filmSentence(introduces: introduces, childName: childName)) else { return }
        music?.setVolume(Self.musicVolumeWhileSpeaking, fadeDuration: 0.3)
        voice.onEmpty = { [weak self] in
            self?.music?.setVolume(1, fadeDuration: 0.8)
        }
        if !voice.enqueue(url) { music?.setVolume(1, fadeDuration: 0.3) }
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

    /// Lumi erzählt nach der Landung noch etwas, während die Melodie ausklingt.
    func lowerMusic() {
        music?.setVolume(Self.musicVolumeWhileSpeaking * 0.6, fadeDuration: 0.5)
    }

    /// Bevor Lumi zuhört, ist die Melodie zu Ende.
    func fadeOutMusic() {
        music?.setVolume(0, fadeDuration: 0.4)
    }
}

/// Der Film über den ganzen Bildschirm.
struct LumiOpeningView: View {
    let opening: LumiOpening

    /// Farbe des letzten Filmbilds (Licht aus dem Fenster)
    private var windowLight: Color {
        opening.daytime ? Color(red: 250 / 255, green: 226 / 255, blue: 176 / 255) : Color(red: 246 / 255, green: 196 / 255, blue: 112 / 255)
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

/// Lumi sagt außerhalb des Gesprächs ein paar fertige Sätze, mit bewegtem Schnabel. Ohne Mikrofon, Stummschalter gilt.
@MainActor
final class LumiNarrator {
    private let player = LumiVoicePlayer(speechRate: ParentSettingsLimits.defaultSpeechRate)
    private let director: LumiPuppetDirector

    init(director: LumiPuppetDirector) {
        self.director = director
        player.onStart = { [weak director] in director?.loop(.speaking) }
        player.onLevel = { [weak director] level in director?.voice(level) }
        player.onEmpty = { [weak director] in director?.loop(.idleLoop) }
    }

    func say(_ sentences: [String]) {
        for sentence in sentences {
            guard let url = LumiScript.recording(for: sentence) else { continue }
            _ = player.enqueue(url)
        }
    }

    func stop() {
        guard !player.isEmpty else { return }
        player.stop()
        director.loop(.idleLoop)
    }
}

/// Was Lumi beim Start zu wem sagt.
@MainActor
enum LumiStartGreeting {
    static let introducedKey = "lumi.hasIntroducedHerself"
    static let factKey = "lumi.startFactIndex"
    /// Jahreszeit, zu der Lumi zuletzt gegrüßt hat
    static let seasonKey = "lumi.greetedSeason"

    /// Vorname des Kindes, das gerade mit Lumi spielt (nur vom Gerät gelesen)
    static func childName(in store: LocalMemoryStore) -> String? {
        guard let id = try? ActiveChildResolver(store: store).resolve() else { return nil }
        return try? store.profile(id: id)?.name
    }

    static func makeOpening(store: LocalMemoryStore, defaults: UserDefaults = .standard) -> LumiOpening? {
        let name = childName(in: store)
        let introduces = DebugLaunchOptions.forcedIntroduction ?? (name == nil || !defaults.bool(forKey: introducedKey))
        return LumiOpening(daytime: TreeHouse.isDaytimeNow, introduces: introduces, childName: name)
    }

    /// Was Lumi nach der Landung erzählt: bei der Vorstellung etwas mehr, sonst jedes Mal etwas anderes über sich.
    /// An Festtagen gehört der Gruß immer dazu, sonst einmal zu Beginn einer neuen Jahreszeit.
    static func sentencesAfterLanding(
        _ opening: LumiOpening,
        season: LumiSeason = .today,
        script: LumiScript = .bundled,
        defaults: UserDefaults = .standard
    ) -> [String] {
        let isNewSeason = defaults.string(forKey: seasonKey) != season.rawValue
        let festive = season.isFeast || isNewSeason ? script.moment(season.greetingID) : nil
        if opening.wasSkipped { return [LumiNames.bundled.hello(opening.childName)] + (season.isFeast ? [festive].compactMap { $0 } : []) }
        defaults.set(season.rawValue, forKey: seasonKey)
        if opening.introduces {
            defaults.set(true, forKey: introducedKey)
            let hello = opening.childName.map { LumiNames.bundled.hello($0) }
            // Am Festtag trägt sie nicht die blaue Mütze, von der sie sonst erzählt.
            return [hello, festive, script.topicSentence("wohnen"), season.hat == nil ? script.topicSentence("muetze") : nil].compactMap { $0 }
        }
        if let festive { return [festive] }
        let facts = script.aboutLumi.filter { season.hat == nil || !$0.contains("Mütze") }
        guard !facts.isEmpty else { return [] }
        let index = defaults.integer(forKey: factKey)
        defaults.set(index + 1, forKey: factKey)
        return [facts[index % facts.count]]
    }
}
