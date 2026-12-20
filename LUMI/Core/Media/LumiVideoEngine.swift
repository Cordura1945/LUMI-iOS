import AVFoundation
import Observation
import OSLog
import UIKit

/// Spielt Lumis Videoclips ab: Einmal-Clips (z. B. Aufwachen + Intro) gehen ohne Lücke in eine Dauerschleife über.
///
/// Technik: Die Einmal-Clips liegen als erste Elemente in einer `AVQueuePlayer`-Warteschlange,
/// dahinter hängt ein `AVPlayerLooper` seine Schleifen-Kopien (`.loopingItemsFollowExistingItems`, iOS 17).
/// Dadurch gibt es beim Übergang und beim Überspringen kein schwarzes Bild.
@MainActor
@Observable
final class LumiVideoEngine {
    enum Phase: Equatable {
        /// Noch nichts gestartet
        case idle
        /// Clip-Dateien werden geladen
        case preparing
        /// Ein Einmal-Clip läuft
        case oneShot(LumiClip)
        /// Eine Dauerschleife läuft
        case looping(LumiClip)
        /// Keine passende Videodatei im Bundle gefunden
        case unavailable
    }

    private(set) var phase: Phase = .idle {
        didSet {
            guard phase != oldValue else { return }
            updatePuppetForIntro(from: oldValue, to: phase)
        }
    }

    /// Lumis Figur: die 3D-Lumi (`Lumi.html`) oder, als Rückfall, die Rive-Figur (`lumi_eule.riv`).
    /// Ist eine Figur da, zeigt die Bühne sie statt des Videos; die Videos laufen nur noch unsichtbar
    /// und stumm weiter (Takt des Aufwachens).
    @ObservationIgnored private(set) var puppet: (any LumiPuppetControlling)?
    /// Die 3D-Figur, falls sie gerade Lumi zeigt.
    var figure3D: Lumi3DFigure? { puppet as? Lumi3DFigure }
    /// Die Rive-Figur, falls sie gerade Lumi zeigt.
    var rivePuppet: LumiRivePuppet? { puppet as? LumiRivePuppet }
    /// Übersetzt die Clip-Befehle in Signale für die Figur.
    @ObservationIgnored let puppetDirector = LumiPuppetDirector()
    /// Wie stark das Zimmer gerade abgedunkelt ist (0 … 0,45), z. B. wenn das Kind müde ist.
    private(set) var roomDimming: Double = 0

    /// `true`, sobald das Intro vorbei oder übersprungen ist (oder kein Video vorhanden ist).
    var hasFinishedOneShot: Bool {
        switch phase {
        case .looping, .unavailable: true
        case .idle, .preparing, .oneShot: false
        }
    }

    let player: AVQueuePlayer

    @ObservationIgnored private var looper: AVPlayerLooper?
    /// Noch ausstehende Einmal-Clips in Abspielreihenfolge (der erste läuft gerade).
    @ObservationIgnored private var oneShotItems: [(clip: LumiClip, item: AVPlayerItem)] = []
    @ObservationIgnored private var activeLoopClip: LumiClip?
    /// Vorlage der Schleife, solange noch mehr als ein Einmal-Clip aussteht. `AVPlayerLooper` würde seine
    /// Kopien sonst direkt hinter dem laufenden Clip einreihen und die folgenden Einmal-Clips überspringen.
    @ObservationIgnored private var deferredLoopItem: AVPlayerItem?
    /// Einmal-Clips des laufenden Auftrags, solange sie noch geladen werden.
    @ObservationIgnored private var pendingOneShots: [LumiClip] = []
    @ObservationIgnored private var requestGeneration = 0
    @ObservationIgnored private var currentItemObservation: NSKeyValueObservation?
    private let notificationTokens = NotificationTokenBag()

    private static let logger = Logger(subsystem: "de.lumi.app", category: "LumiVideoEngine")
    private let bundle: Bundle

    init(bundle: Bundle = .main) {
        self.bundle = bundle
        player = AVQueuePlayer()
        player.isMuted = true
        player.automaticallyWaitsToMinimizeStalling = false
        observeCurrentItem()
        observeAppLifecycle()
        puppetDirector.onRoomDimming = { [weak self] level in
            self?.roomDimming = level
        }
    }

    // MARK: - Rive-Figur

    /// Verbindet die Rive-Figur. Ohne ladbare `.riv`-Datei bleibt alles beim Video.
    func attach(puppet: LumiRivePuppet) {
        guard puppet.isAvailable else { return }
        self.puppet = puppet
        puppetDirector.puppet = puppet
    }

    /// Verbindet die 3D-Figur. Kann sie auf dem Gerät nicht dargestellt werden, übernimmt die Rive-Figur
    /// (oder das Video, wenn auch die fehlt).
    func attach(figure: Lumi3DFigure, fallback: @escaping @MainActor () -> LumiRivePuppet = { LumiRivePuppet() }) {
        guard figure.isAvailable else {
            attach(puppet: fallback())
            return
        }
        puppet = figure
        puppetDirector.puppet = figure
        figure.onTouch = { [weak self] zone in
            self?.puppetDirector.touched(zone)
        }
        figure.onFailure = { [weak self, weak figure] in
            guard let self, let figure, self.puppet === figure else { return }
            self.puppet = nil
            self.puppetDirector.puppet = nil
            self.attach(puppet: fallback())
        }
    }

    /// Mit 3D-Figur entfällt das stumme Vorstellungsvideo: Lumi winkt beim Aufwachen und begrüßt
    /// das Kind danach selbst im Gespräch.
    private var skipsIntroVideo: Bool {
        figure3D != nil
    }

    /// Mit Rive-Figur bleibt der Video-Ton stumm: Lumi spricht nur mit ihrer ElevenLabs-Stimme.
    private func updatePuppetForIntro(from oldPhase: Phase, to newPhase: Phase) {
        if newPhase == .oneShot(.introLanding) {
            puppetDirector.react(.introLanding)
        }
    }

    // MARK: - Öffentliche Steuerung

    /// Startet das Intro genau einmal; danach läuft `idle_loop`.
    func startIntroIfNeeded() {
        guard phase == .idle else { return }
        play(.introLanding, thenLoop: .idleLoop)
    }

    /// Start-Ritual: Lumi öffnet die Augen (`wake_up`). Beim ersten Aufwachen nach App-Start
    /// folgt direkt ihre Vorstellung, später (z. B. nach einer Geschichte) nur die ruhige Schleife.
    func wakeUp() {
        if phase == .idle, !skipsIntroVideo {
            playSequence([.wakeUp, .introLanding], thenLoop: .idleLoop)
        } else {
            play(.wakeUp, thenLoop: .idleLoop)
        }
    }

    /// Spielt einen Einmal-Clip und wechselt danach nahtlos in die angegebene Schleife.
    func play(_ clip: LumiClip, thenLoop loop: LumiClip) {
        playSequence([clip], thenLoop: loop)
    }

    /// Spielt mehrere Einmal-Clips nacheinander und wechselt danach nahtlos in die Schleife.
    /// Fehlende Dateien werden übersprungen.
    func playSequence(_ clips: [LumiClip], thenLoop loop: LumiClip) {
        // Die Vorstellung meldet sich selbst, sobald sie wirklich läuft (siehe `updatePuppetForIntro`).
        for clip in clips where clip != .introLanding {
            puppetDirector.react(clip)
        }
        puppetDirector.loop(loop)
        enqueue(oneShots: clips, loop: loop)
    }

    /// Wechselt direkt in eine Dauerschleife.
    func loop(_ clip: LumiClip) {
        puppetDirector.loop(clip)
        enqueue(oneShots: [], loop: clip)
    }

    /// Wechselt die Dauerschleife nur, wenn sich der tatsächlich gespielte Clip ändert.
    /// Fehlt z. B. `speaking.mp4`, läuft `idle_loop` einfach ruhig weiter, ohne neu zu starten.
    func switchLoop(to clip: LumiClip) {
        puppetDirector.loop(clip)
        guard let target = availableLoop(for: clip) else {
            loop(clip)
            return
        }
        switch phase {
        case .looping(let current) where current == target:
            return
        case .oneShot, .preparing:
            // Nach dem laufenden Einmal-Clip folgt ohnehin diese Schleife.
            if activeLoopClip == target { return }
        case .idle, .looping, .unavailable:
            break
        }
        loop(clip)
    }

    /// Spielt einen Einmal-Clip (z. B. `happy`), falls die Datei vorhanden ist; sonst bleibt die Schleife ungestört.
    func react(with clip: LumiClip, thenLoop loopClip: LumiClip) {
        // Die Figur reagiert immer, auch wenn es zu dieser Reaktion kein Video gibt.
        puppetDirector.react(clip)
        guard clip.url(in: bundle) != nil else {
            switchLoop(to: loopClip)
            return
        }
        puppetDirector.loop(loopClip)
        enqueue(oneShots: [clip], loop: loopClip)
    }

    /// Welche Schleife tatsächlich liefe (ohne Fehlermeldung im Log).
    private func availableLoop(for clip: LumiClip) -> LumiClip? {
        if clip.url(in: bundle) != nil { return clip }
        if LumiClip.idleLoop.url(in: bundle) != nil { return .idleLoop }
        return nil
    }

    /// Überspringt den laufenden Einmal-Clip sofort (Antippen des Bildschirms).
    /// Folgt noch ein weiterer Einmal-Clip (z. B. Intro nach dem Aufwachen), startet dieser.
    func skipOneShot() {
        switch phase {
        case .preparing:
            // Noch nicht gestartet: den ersten Einmal-Clip gar nicht erst abspielen.
            if let activeLoopClip {
                enqueue(oneShots: Array(pendingOneShots.dropFirst()), loop: activeLoopClip)
            }
        case .oneShot:
            guard let current = oneShotItems.first, player.currentItem === current.item else { return }
            if looper != nil || oneShotItems.count > 1 {
                // Bei mehreren Einmal-Clips hängt die Schleife erst am letzten (siehe `deferredLoopItem`).
                player.advanceToNextItem()
                syncPhaseWithCurrentItem()
            } else {
                player.pause()
                player.removeAllItems()
                oneShotItems = []
                phase = .unavailable
            }
        case .idle, .looping, .unavailable:
            return
        }
    }

    // MARK: - Warteschlange aufbauen

    private func enqueue(oneShots: [LumiClip], loop requestedLoop: LumiClip) {
        requestGeneration += 1
        let generation = requestGeneration

        let oneShotSources: [(clip: LumiClip, url: URL)] = oneShots.compactMap { clip in
            guard let url = clip.url(in: bundle) ?? logMissing(clip) else { return nil }
            return (clip, url)
        }
        let resolvedLoop = resolveLoop(requestedLoop)
        activeLoopClip = resolvedLoop?.clip
        pendingOneShots = oneShotSources.map(\.clip)
        phase = .preparing

        Task { [weak self] in
            // Laut Apple-Doku die Dauer vor dem Looper laden, damit der Main-Thread nicht blockiert.
            var loopItem: AVPlayerItem?
            if let resolvedLoop {
                let asset = AVURLAsset(url: resolvedLoop.url)
                do {
                    _ = try await asset.load(.duration)
                    loopItem = AVPlayerItem(asset: asset)
                } catch {
                    Self.logger.error("Schleife \(resolvedLoop.clip.rawValue, privacy: .public) konnte nicht geladen werden: \(error.localizedDescription, privacy: .public)")
                }
            }
            guard let self, generation == self.requestGeneration else { return }
            self.buildQueue(oneShots: oneShotSources, loopItem: loopItem)
        }
    }

    private func buildQueue(oneShots: [(clip: LumiClip, url: URL)], loopItem: AVPlayerItem?) {
        player.pause()
        looper?.disableLooping()
        looper = nil
        player.removeAllItems()
        oneShotItems = []
        deferredLoopItem = nil

        var previous: AVPlayerItem?
        for source in oneShots {
            let item = AVPlayerItem(url: source.url)
            player.insert(item, after: previous)
            oneShotItems.append((source.clip, item))
            previous = item
        }
        if let first = oneShotItems.first {
            player.isMuted = !first.clip.playsOwnAudio || puppet != nil
            phase = .oneShot(first.clip)
        }

        if let loopItem {
            if oneShotItems.count > 1 {
                // Schleife erst anhängen, wenn der letzte Einmal-Clip läuft.
                deferredLoopItem = loopItem
            } else {
                startLooper(with: loopItem)
            }
        } else {
            activeLoopClip = nil
        }

        if oneShotItems.isEmpty {
            if let activeLoopClip {
                player.isMuted = true
                phase = .looping(activeLoopClip)
            } else {
                phase = .unavailable
                return
            }
        }

        player.play()
    }

    private func startLooper(with loopItem: AVPlayerItem) {
        deferredLoopItem = nil
        looper = AVPlayerLooper(
            player: player,
            templateItem: loopItem,
            timeRange: .invalid,
            existingItemsOrdering: .loopingItemsFollowExistingItems
        )
    }

    /// Findet die gewünschte Schleife; fehlt sie, wird auf `idle_loop` zurückgegriffen.
    private func resolveLoop(_ clip: LumiClip) -> (clip: LumiClip, url: URL)? {
        if let url = clip.url(in: bundle) {
            return (clip, url)
        }
        logMissing(clip)
        if clip != .idleLoop, let fallback = LumiClip.idleLoop.url(in: bundle) {
            return (.idleLoop, fallback)
        }
        return nil
    }

    @discardableResult
    private func logMissing(_ clip: LumiClip) -> URL? {
        Self.logger.error("Videodatei \(clip.rawValue, privacy: .public).mp4 fehlt im App-Bundle (Target-Mitgliedschaft und „Copy Bundle Resources“ prüfen).")
        return nil
    }

    // MARK: - Beobachtung

    private func observeCurrentItem() {
        currentItemObservation = player.observe(\.currentItem, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                self?.syncPhaseWithCurrentItem()
            }
        }
    }

    /// Liest den aktuellen Zustand des Players (nicht den gemeldeten Wert),
    /// damit verspätete Meldungen nach einem Neuaufbau nichts durcheinanderbringen.
    private func syncPhaseWithCurrentItem() {
        guard case .oneShot = phase else { return }
        guard let current = player.currentItem else {
            if let deferredLoopItem, let activeLoopClip {
                // Alle Einmal-Clips sind (fehlerhaft) weggefallen: direkt in die Schleife.
                oneShotItems = []
                startLooper(with: deferredLoopItem)
                player.isMuted = true
                phase = .looping(activeLoopClip)
                player.play()
            } else if looper == nil {
                oneShotItems = []
                phase = .unavailable
            }
            return
        }
        if let index = oneShotItems.firstIndex(where: { $0.item === current }) {
            // Nächster Einmal-Clip der Reihe läuft (z. B. Intro nach dem Aufwachen).
            oneShotItems.removeFirst(index)
            if oneShotItems.count == 1, let deferredLoopItem {
                startLooper(with: deferredLoopItem)
            }
            let clip = oneShotItems[0].clip
            player.isMuted = !clip.playsOwnAudio || puppet != nil
            if phase != .oneShot(clip) {
                phase = .oneShot(clip)
            }
            return
        }

        oneShotItems = []
        player.isMuted = true
        if let activeLoopClip {
            phase = .looping(activeLoopClip)
        }
    }

    private func observeAppLifecycle() {
        let center = NotificationCenter.default
        notificationTokens.add(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.player.pause()
            }
        })
        notificationTokens.add(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                switch self.phase {
                case .oneShot, .looping: self.player.play()
                case .idle, .preparing, .unavailable: break
                }
            }
        })
    }
}

/// Hält Notification-Beobachter und meldet sie beim Freigeben automatisch ab.
private final class NotificationTokenBag {
    private var tokens: [NSObjectProtocol] = []

    func add(_ token: NSObjectProtocol) {
        tokens.append(token)
    }

    deinit {
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
    }
}
