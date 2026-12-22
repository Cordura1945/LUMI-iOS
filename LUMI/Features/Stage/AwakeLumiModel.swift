import Foundation
import Observation
import OSLog

/// Was auf Lumis Vollbild-Bühne passiert, solange sie wach ist.
///
/// Ablauf: Gespräch → (Kind wünscht sich eine Nest-Geschichte) → Geschichte → Lumi schläft ein.
/// Kann Lumi nicht live sprechen (kein Internet, Tageslimit erreicht, Server nicht erreichbar),
/// erzählt sie stattdessen eine Nest-Geschichte, die auf dem Gerät liegt.
/// Nur wenn Eltern etwas tun müssen (Mikrofon erlauben, erstes Kind anlegen), erscheint ein Hinweis.
@MainActor
@Observable
final class AwakeLumiModel {
    enum Mode: Equatable {
        /// Noch nicht gestartet
        case waiting
        /// Live-Gespräch läuft (oder verbindet gerade)
        case talking
        /// Eine Nest-Geschichte läuft
        case story(NestStory)
        /// Eltern müssen kurz etwas tun
        case parentNeeded(ParentNotice)
        /// Vorbei: Lumi schläft wieder ein
        case asleep
    }

    enum ParentNotice: Equatable {
        case microphoneDenied
        case noChildProfile
        /// Deutsche Spracherkennung auf dem Gerät fehlt oder ist nicht erlaubt
        case localSpeechUnavailable
        /// Modelldatei fehlt
        case localModelMissing
        /// Modell ließ sich nicht laden (meist zu wenig Speicher)
        case localModelFailed

        /// Kann das Kind ohne Erwachsene mit Tippen weitermachen?
        var allowsTapping: Bool { self != .noChildProfile }
    }

    private(set) var mode: Mode = .waiting
    private(set) var conversation: ConversationModel?
    private(set) var storyPlayer: StoryPlayerModel?

    /// Lumi ist eingeschlafen (Gute Nacht, Geschichte zu Ende, Stille, Zeit um).
    @ObservationIgnored var onFallAsleep: (() -> Void)?
    /// Die KI möchte mit dem Kind in eine Welt fliegen; liefert die Rückmeldung für die KI.
    @ObservationIgnored var onTravel: ((LumiPlace) -> String)?

    @ObservationIgnored private let store: LocalMemoryStore
    @ObservationIgnored private let video: LumiVideoEngine
    private(set) var realtimeMode: RealtimeMode
    /// Womit das Gespräch begann, falls es danach mit Tippen weitergeht
    @ObservationIgnored private var beginning: (opening: String?, note: LumiNote?) = (nil, nil)
    /// Welt, in der das Gespräch beginnt
    @ObservationIgnored var place: LumiPlace = .baumhaus
    @ObservationIgnored private let catalog: StoryCatalog
    @ObservationIgnored private let makeNarrator: @MainActor (NestStory) -> StoryNarrator
    @ObservationIgnored private var childID: UUID?
    @ObservationIgnored private var isStopped = false
    @ObservationIgnored private var sleepTask: Task<Void, Never>?

    /// Kurze Ruhe nach dem Ende einer Geschichte, bevor Lumi einschläft
    static let pauseBeforeSleepSeconds: TimeInterval = 2.5

    private static let logger = Logger(subsystem: "de.lumi.app", category: "AwakeLumi")

    init(
        store: LocalMemoryStore,
        video: LumiVideoEngine,
        realtimeMode: RealtimeMode,
        catalog: StoryCatalog = .bundled,
        makeNarrator: @escaping @MainActor (NestStory) -> StoryNarrator = { StoryNarratorFactory.makeNarrator(for: $0) }
    ) {
        self.store = store
        self.video = video
        self.realtimeMode = realtimeMode
        self.catalog = catalog
        self.makeNarrator = makeNarrator
    }

    // MARK: - Start & Ende

    /// Lumi soll auf etwas reagieren (Welt, Spiel). Läuft noch kein Gespräch, beginnt es damit.
    func tell(_ note: LumiNote) {
        guard !isStopped else { return }
        if let conversation, mode == .talking {
            conversation.tellLumi(note)
        } else if mode == .waiting {
            Task { await begin(note: note) }
        }
    }

    /// Sucht das Kind, das gerade zuhört, und beginnt das Gespräch.
    /// `opening` ersetzt Lumis Begrüßung (z. B. „Juhu, wir sind im Wolkenland!“); `note` bekommt Lumi danach:
    /// still als Hintergrund, wenn es einen eigenen ersten Satz gibt, sonst als Hinweis, auf den sie antwortet.
    func begin(opening: String? = nil, note: LumiNote? = nil) async {
        guard mode == .waiting, !isStopped else { return }
        beginning = (opening, note)

        do {
            childID = try ActiveChildResolver(store: store).resolve()
        } catch {
            Self.logger.error("Kinderprofil nicht lesbar: \(error.localizedDescription, privacy: .public)")
            childID = nil
        }
        guard let childID else {
            mode = .parentNeeded(.noChildProfile)
            return
        }

        let model = ConversationModel(store: store, video: video, mode: realtimeMode, catalog: catalog)
        model.openingLine = opening
        model.startPlace = place
        model.onTravelRequest = { [weak self] place in
            self?.onTravel?(place) ?? "Verreisen geht gerade nicht, ihr bleibt hier. Sag es dem Kind freundlich und spielt hier weiter."
        }
        model.onPhaseChange = { [weak self] phase in
            self?.conversationChanged(to: phase)
        }
        conversation = model
        mode = .talking
        if let note {
            model.tellLumi(note, spoken: opening == nil)
        }
        await model.start(childID: childID)
    }

    /// Mikrofon, Erkennung oder Modell fehlen: Das Kind macht mit Tippen weiter, auf dem Gerät und ohne Mikrofon.
    /// Fehlt das Modell, antwortet Lumi mit den vorbereiteten Sätzen; die Anzeige auf der Bühne sagt das auch.
    func continueByTapping() async {
        guard !isStopped, case .parentNeeded(let notice) = mode, notice.allowsTapping else { return }
        if case .localModel(let id, _) = realtimeMode, notice != .localModelMissing, notice != .localModelFailed {
            realtimeMode = .localModel(id, .tap)
        } else {
            realtimeMode = .prepared(.tap)
        }
        mode = .waiting
        await begin(opening: beginning.opening, note: beginning.note)
    }

    /// Bühne wird verlassen (Elternbereich, Lumi schläft ein): alles sofort beenden, ohne Rückmeldung.
    func stop() {
        guard !isStopped else { return }
        isStopped = true
        sleepTask?.cancel()
        sleepTask = nil
        conversation?.onPhaseChange = nil
        conversation?.leave()
        conversation = nil
        if storyPlayer != nil {
            storyPlayer?.onFinish = nil
            storyPlayer?.stop()
            storyPlayer = nil
            AudioSessionManager.endStoryPlayback()
        }
        mode = .asleep
    }

    /// App geht in den Hintergrund: Das Gespräch endet (Lumi schläft danach ein).
    /// Eine Nest-Geschichte läuft weiter, auch bei gesperrtem Bildschirm.
    func appWentToBackground() {
        conversation?.appWentToBackground()
    }

    /// Eine durch einen Anruf o. Ä. angehaltene Geschichte läuft weiter.
    func resumeStoryIfPaused() {
        guard let storyPlayer, storyPlayer.state == .paused else { return }
        storyPlayer.play()
    }

    func acknowledgeAlert() {
        conversation?.acknowledgeAlert()
    }

    // MARK: - Gesprächsverlauf

    private func conversationChanged(to phase: ConversationModel.Phase) {
        guard !isStopped else { return }
        switch phase {
        case .preparing, .connecting, .live, .closing:
            return
        case .ended(.story):
            if let story = conversation?.requestedStory {
                play(story)
            } else {
                fallAsleep()
            }
        case .ended:
            fallAsleep()
        case .failed where conversation?.failure?.parentNotice != nil:
            let notice = conversation?.failure?.parentNotice
            releaseConversation()
            mode = notice.map(Mode.parentNeeded) ?? .asleep
        case .dailyLimitReached, .failed:
            // Lumi kann gerade nicht live sprechen: Sie erzählt eine Geschichte aus ihrem Nest.
            if let story = catalog.stories.randomElement() {
                play(story)
            } else {
                fallAsleep()
            }
        case .microphoneDenied:
            releaseConversation()
            mode = .parentNeeded(.microphoneDenied)
        case .noChildSelected:
            releaseConversation()
            mode = .parentNeeded(.noChildProfile)
        }
    }

    private func releaseConversation() {
        conversation?.onPhaseChange = nil
        conversation = nil
    }

    // MARK: - Nest-Geschichte

    private func play(_ story: NestStory) {
        releaseConversation()
        video.switchLoop(to: .idleLoop)
        _ = AudioSessionManager.claim()
        AudioSessionManager.configureForStoryPlayback()

        let player = StoryPlayerModel(story: story, narrator: makeNarrator(story))
        let listenerID = childID
        let store = store
        player.onFirstPlay = { story in
            guard let listenerID else { return }
            do {
                try store.recordStoryListen(story, childID: listenerID)
            } catch {
                Self.logger.error("Gehörte Geschichte nicht gespeichert: \(error.localizedDescription, privacy: .public)")
            }
        }
        player.onFinish = { [weak self] in
            self?.storyFinished()
        }
        storyPlayer = player
        mode = .story(story)
        player.play()
    }

    private func storyFinished() {
        guard !isStopped else { return }
        sleepTask?.cancel()
        sleepTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.pauseBeforeSleepSeconds))
            guard !Task.isCancelled, let self, !self.isStopped else { return }
            self.storyPlayer = nil
            AudioSessionManager.endStoryPlayback()
            self.fallAsleep()
        }
    }

    // MARK: - Einschlafen

    private func fallAsleep() {
        guard !isStopped else { return }
        releaseConversation()
        mode = .asleep
        video.react(with: .fallAsleep, thenLoop: .idleLoop)
        onFallAsleep?()
    }
}

private extension RealtimeFailure {
    /// Offline-Probleme, die ein Erwachsener beheben kann. Bei Online-Problemen erzählt Lumi wie bisher eine Nest-Geschichte.
    var parentNotice: AwakeLumiModel.ParentNotice? {
        switch self {
        case .localSpeechUnavailable: .localSpeechUnavailable
        case .localModelMissing: .localModelMissing
        case .localModelFailed: .localModelFailed
        case .notConfigured, .tokenUnavailable, .microphoneUnavailable, .connectionLost: nil
        }
    }
}
