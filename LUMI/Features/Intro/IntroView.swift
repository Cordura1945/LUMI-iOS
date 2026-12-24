import AVFoundation
import SwiftData
import SwiftUI
import UIKit

/// Lumis einziger Kinder-Screen. Lumi schläft, bis das Kind sie antippt. Dann wacht sie in einer ruhigen
/// Sequenz auf (Laterne leuchtet, Licht hüllt sie ein), füllt den ganzen Bildschirm und stellt sich vor.
/// Danach beginnt sofort das Gespräch: Das Kind spricht nur, es gibt keine Knöpfe, Blasen oder Texte.
/// Eltern erreichen ihren Bereich über ein unsichtbares Feld oben rechts (3 Sekunden gedrückt halten).
struct IntroView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(LumiVideoEngine.self) private var engine
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: WakeStep = .sleeping
    @State private var wakeTask: Task<Void, Never>?
    @State private var didRunDebugWake = false
    @State private var awakeModel: AwakeLumiModel?
    /// Tageszeit beim Aufwachen: Tagsüber wird das Baumhaus hell und die Bauchlampe geht aus.
    @State private var wokeInDaylight = TreeHouse.isDaytimeNow
    /// Wetter im Fenster (Schnee im Winter, Blätter im Herbst, manchmal Regen)
    @State private var weather = DebugLaunchOptions.forcedWeather ?? TreeHouseWeather.of(.now)
    /// Wo Lumi gerade ist: Baumhaus oder eine der vier Spielwelten
    @State private var place: LumiPlace = DebugLaunchOptions.forcedPlace ?? .baumhaus
    /// Jahreszeit und Feste: Schmuck, Mütze, Gruß
    @State private var season = LumiSeason.today
    @State private var room = LumiRoomModel()
    @State private var shelf = LumiShelf()
    /// Laufendes Spiel in einer Welt
    @State private var game: LumiGame? = DebugLaunchOptions.forcedGame
    /// Lumi fliegt gerade eine gemalte Linie nach.
    @State private var pathTask: Task<Void, Never>?
    @State private var isFollowingPath = false
    /// Gerade gefundenes Fundstück, schwebt kurz über Lumi
    @State private var freshSouvenir: LumiSouvenir?
    @State private var travelTask: Task<Void, Never>?
    @State private var idleSleepTask: Task<Void, Never>?
    /// Reise zwischen den Welten: wo Lumi gerade fliegt
    @State private var flight: LumiFlightPose = .home
    @State private var isBehindWall = false
    @State private var isLumiVisible = true
    @State private var isTraveling = false
    @State private var tourTask: Task<Void, Never>?
    /// Das Kind hat schon getippt, während die 3D-Lumi noch lädt: Sie wacht auf, sobald sie da ist.
    @State private var wakeIsWaiting = false
    /// Der Startfilm; seine Melodie klingt noch nach, während Lumi schon landet.
    @State private var startMusic: LumiOpening?
    @State private var openingTask: Task<Void, Never>?
    /// Lumi begrüßt das Kind und erzählt etwas von sich, ohne dass ein Gespräch läuft.
    @State private var narrator: LumiNarrator?

    /// Lumi ist wach und hat sich fertig vorgestellt: Jetzt darf das Gespräch beginnen.
    private var isReadyToTalk: Bool {
        step == .awake && engine.hasFinishedOneShot
    }

    /// Die 3D-Lumi ist geladen und schläft sichtbar (oder es gibt keine, dann übernimmt der Rückfall).
    private var isFigureReady: Bool {
        activeFigure3D?.isShown ?? true
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = StageLayout(size: geometry.size, isFullscreen: step >= .blooming)

            ZStack(alignment: .top) {
                if let figure = activeFigure3D {
                    // Lumi V8 (3D) im Baumhaus: nachts Schlafmodus, nach dem Aufwachen je nach Tageszeit.
                    // In den Spielwelten wechselt die Kulisse.
                    if place == .baumhaus {
                        TreeHouseBackdrop(night: TreeHouse.nightAmount(for: step, daytime: wokeInDaylight), dimming: engine.roomDimming)
                            .transition(.opacity)

                        TreeHouseLife(
                            night: TreeHouse.nightAmount(for: step, daytime: wokeInDaylight),
                            lantern: figure.lanternLevel,
                            isAwake: step == .awake,
                            weather: weather,
                            showsFireworks: season == .silvester
                        )

                        LumiRoomDecor(season: season, room: room, shelf: shelf, night: TreeHouse.nightAmount(for: step, daytime: wokeInDaylight))
                            .transition(.opacity)
                    } else {
                        LumiWorldBackdrop(place: place)
                            .transition(.opacity)
                        if season.hasSnowman, place == .fluesterwald || place == .maerchendorf {
                            QuietSnowfall()
                                .transition(.opacity)
                        }
                    }

                    Lumi3DStage(
                        figure: figure,
                        groundFraction: place.groundFraction,
                        pose: flight,
                        isBehindWall: isBehindWall,
                        isVisible: isLumiVisible,
                        sleepingPicture: season.sleepingPicture
                    ) {
                        handleTap()
                    }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(stageAccessibilityLabel)
                        .accessibilityHint(step == .sleeping ? "Doppelt tippen, um Lumi zu wecken." : "")
                        .accessibilityAddTraits(step == .sleeping ? .isButton : .isImage)
                        .accessibilityAction {
                            handleTap()
                        }

                    if step == .awake, place == .baumhaus, !isTraveling, wokeInDaylight, weather.allowsButterfly {
                        TreeHouseButterfly { point in
                            figure.watch(point, screen: geometry.size, groundFraction: place.groundFraction)
                        }
                    }

                    if step == .awake, place == .baumhaus, !isTraveling, showsWorldControls {
                        LumiRoomTouches(season: season, room: room) { moment in
                            say(moment)
                        } onReact: { behavior in
                            engine.puppetDirector.behave(behavior)
                        } onFound: { souvenir in
                            bringHome(souvenir)
                        }
                    }

                    if step == .awake, !isTraveling, showsWorldControls {
                        worldControls
                            .transition(.opacity)
                    }

                    TreeHouseSleepCaption {
                        handleTap()
                    }
                    .opacity(wakeIsWaiting ? 0 : step.sleepTextOpacity)
                    .animation(.easeOut(duration: 0.4), value: wakeIsWaiting)
                    .allowsHitTesting(step == .sleeping && !wakeIsWaiting)
                } else {
                    NightSkyBackground(starVisibility: step.starVisibility)
                        .ignoresSafeArea()

                    LumiDaylightBackdrop()
                        .ignoresSafeArea()
                        .opacity(step.dawn)

                    LumiWakeStage(step: step, player: engine.player, lantern: lanternState, puppet: engine.rivePuppet)
                        .frame(width: layout.stageSide, height: layout.stageSide)
                        .position(x: geometry.size.width / 2, y: layout.stageCenterY)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(stageAccessibilityLabel)
                        .accessibilityHint(step == .sleeping ? "Doppelt tippen, um Lumi zu wecken." : "")
                        .accessibilityAddTraits(step == .sleeping ? .isButton : .isImage)
                        .accessibilityAction {
                            handleTap()
                        }

                    SleepCaption()
                        .padding(.top, layout.captionTop)
                        .padding(.horizontal, LumiMetrics.screenPadding)
                        .opacity(step.sleepTextOpacity)
                }

                if let awakeModel, step == .awake, activeFigure3D != nil, !isTraveling {
                    talkControls(for: awakeModel)
                }

                if let awakeModel {
                    AwakeLumiOverlays(model: awakeModel) {
                        openParentArea()
                    }
                }

                if let freshSouvenir {
                    GeometryReader { overlay in
                        Image(freshSouvenir.imageName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 120, height: 130)
                            .background(Circle().fill(RadialGradient(colors: [Color(hex: 0xFFE9A8).opacity(0.85), .clear], center: .center, startRadius: 6, endRadius: 120)).frame(width: 240, height: 240))
                            .position(x: overlay.size.width / 2, y: overlay.size.height * 0.3)
                    }
                    .allowsHitTesting(false)
                    .transition(.offset(y: 80).combined(with: .scale(scale: 0.3)).combined(with: .opacity))
                    .accessibilityHidden(true)
                }

                if room.showsShelf {
                    LumiShelfPanel(shelf: shelf) { souvenir in
                        say(souvenir.momentID)
                    } onClose: {
                        room.showsShelf = false
                    }
                    .transition(.opacity)
                    .onAppear {
                        if shelf.found.isEmpty { say("regal_leer") }
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                HiddenParentCorner {
                    openParentArea()
                }
            }
            .overlay {
                if let opening = coordinator.opening {
                    LumiOpeningView(opening: opening)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            handleTap()
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: awakeModel?.mode)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: room.showsShelf)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: isTraveling)
        .onChange(of: treeHouseLighting) { _, lighting in
            engine.puppetDirector.light(lighting)
        }
        .onChange(of: step) { _, newStep in
            activeFigure3D?.setAllowsTouches(newStep == .awake)
        }
        .onAppear {
            engine.puppetDirector.light(treeHouseLighting)
            activeFigure3D?.wear(hat: season.hat)
            activeFigure3D?.setAllowsTouches(step == .awake)
            if let opening = coordinator.opening {
                playOpening(opening)
            } else if coordinator.isLumiAwake {
                // Direktstart ohne Schlaf-Screen (nur DEBUG/CI)
                if step != .awake {
                    step = .awake
                }
                engine.puppetDirector.wakeUp()
                if DebugLaunchOptions.skipsIntro {
                    engine.loop(.idleLoop)
                } else {
                    engine.startIntroIfNeeded()
                }
            } else {
                runDebugWakeIfRequested()
            }
            beginTalkingIfReady()
            startDebugTourIfRequested()
        }
        .onChange(of: isFigureReady) { _, isReady in
            guard isReady, wakeIsWaiting else { return }
            Task { @MainActor in
                // Erst die weiche Überblendung vom Standbild abwarten, dann öffnet Lumi die Augen.
                try? await Task.sleep(for: .milliseconds(700))
                guard wakeIsWaiting else { return }
                wake()
            }
        }
        .onChange(of: step) { _, newStep in
            // Erst jetzt, sonst blinkt „Pssst … Lumi schläft“ beim Aufwachen noch einmal auf.
            if newStep != .sleeping { wakeIsWaiting = false }
        }
        .onChange(of: isReadyToTalk) { _, _ in
            beginTalkingIfReady()
        }
        .onChange(of: coordinator.isLumiAwake) { _, isAwake in
            // Gute Nacht, Geschichte zu Ende oder Elternbereich: Lumi schläft wieder ein.
            guard !isAwake else { return }
            endGreeting()
            // Die Figur schläft mit ein (schläft sie schon, passiert nichts). Geschlafen wird zu Hause.
            travelTask?.cancel()
            idleSleepTask?.cancel()
            tourTask?.cancel()
            stopFollowingPath()
            game = nil
            room.showsShelf = false
            place = .baumhaus
            resetFlight()
            engine.puppetDirector.react(.fallAsleep)
            wakeTask?.cancel()
            wakeTask = nil
            stopAwakeModel()
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.2)) {
                step = .sleeping
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                coordinator.opening?.skip()
                endGreeting()
                awakeModel?.appWentToBackground()
            }
        }
        .onDisappear {
            wakeTask?.cancel()
            wakeTask = nil
            travelTask?.cancel()
            tourTask?.cancel()
            stopAwakeModel()
        }
    }

    // MARK: - 3D-Lumi im Baumhaus

    /// Die 3D-Figur, solange sie dargestellt werden kann (sonst zeigt die Bühne Rive oder Video).
    private var activeFigure3D: Lumi3DFigure? {
        guard let figure = engine.figure3D, !figure.hasFailed else { return nil }
        return figure
    }

    private var treeHouseLighting: LumiLighting {
        switch place {
        case .baumhaus:
            TreeHouse.lighting(for: step, daytime: wokeInDaylight)
        case .fluesterwald:
            // Abendlicht im Wald: Lumis Laterne leuchtet
            LumiLighting(night: false, lantern: true)
        case .wolkenland, .maerchendorf, .geheimesBaumhaus:
            .day
        }
    }

    // MARK: - Startbildschirm und Spielwelten

    /// Knöpfe und Spiele, solange Lumi wach ist.
    @ViewBuilder
    private var worldControls: some View {
        switch place {
        case .baumhaus:
            LumiHomeMenu(
                isTalking: awakeModel?.mode == .talking,
                showsLantern: awakeModel?.conversation?.mode.usesTapInput != true,
                night: TreeHouse.nightAmount(for: step, daytime: wokeInDaylight)
            ) {
                startTalking(note: nil)
            } onPause: {
                pauseTalking()
            } onTravel: { destination in
                travel(to: destination)
            }
        case .wolkenland, .fluesterwald, .maerchendorf, .geheimesBaumhaus:
            if let game {
                LumiGameView(game: game, actions: gameActions, isFlying: isFollowingPath)
                    .id(game)
                    .transition(.opacity)
            } else {
                discoveries
                    .transition(.opacity)
                if awakeModel?.conversation?.mode.usesTapInput != true {
                    gameBench
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        if place != .baumhaus {
            VStack {
                HStack {
                    if game != nil {
                        GameBackButton { endGame() }
                    } else {
                        LumiHomeButton {
                            travel(to: .baumhaus)
                        }
                    }
                    if awakeModel == nil, talksOnlyWhenAsked, game == nil {
                        LumiTalkButton {
                            startTalking(opening: place.welcome, note: place.arrival)
                        }
                    }
                    Spacer()
                }
                Spacer()
            }
            .padding(.leading, 16)
            .padding(.top, 8)
        }
    }

    /// Was in der Welt selbst lebt und sich antippen lässt
    @ViewBuilder
    private var discoveries: some View {
        switch place {
        case .baumhaus: EmptyView()
        case .wolkenland: CloudWorldLife(actions: gameActions)
        case .fluesterwald: ForestWorldLife(groundFraction: place.groundFraction, actions: gameActions)
        case .maerchendorf: VillageWorldLife(actions: gameActions)
        case .geheimesBaumhaus: SecretWorldLife(actions: gameActions)
        }
    }

    /// Die Spiele stehen als Bilder auf einer Bank, so wie zu Hause die Reiseziele.
    private var gameBench: some View {
        let games = LumiGame.games(in: place)
        // Vom geheimen Baumhaus geht es direkt weiter ins Wolkenland.
        let goesOn = place == .geheimesBaumhaus
        let items = games.map(\.benchItem) + (goesOn ? [BenchItem(id: "weiter", label: "Wolken", picture: .place(.wolkenland), accessibilityLabel: "Ins Wolkenland fliegen")] : [])
        return GeometryReader { geometry in
            VStack {
                Spacer(minLength: 0)
                LumiBench(items: items, unit: min(geometry.size.width, 520) / 1170) { index in
                    if index < games.count {
                        begin(games[index])
                    } else {
                        travel(to: .wolkenland)
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    // MARK: - Spiele

    private var gameActions: LumiGameActions {
        LumiGameActions(
            say: { say($0) },
            move: { engine.puppetDirector.perform($0) },
            react: { engine.puppetDirector.behave($0) },
            found: { bringHome($0) },
            fly: { follow(path: $0) },
            event: { worldEvent($0) }
        )
    }

    /// Beim Spielen hört niemand zu: Ein laufendes Gespräch macht Pause, Lumi erzählt nur.
    private func begin(_ newGame: LumiGame) {
        LumiSounds.shared.play(.plopp, volume: 0.5)
        if awakeModel != nil { stopAwakeModel() }
        narrator?.stop()
        keepAwake()
        withAnimation(.easeInOut(duration: 0.4)) { game = newGame }
    }

    private func endGame() {
        narrator?.stop()
        stopFollowingPath()
        keepAwake()
        withAnimation(.easeInOut(duration: 0.4)) { game = nil }
    }

    /// Lumi hebt ab und fliegt die Linie des Kindes nach.
    private func follow(path: [CGPoint]) {
        guard let figure = activeFigure3D, !isFollowingPath, !isTraveling, path.count > 1 else { return }
        isFollowingPath = true
        figure.setAllowsTouches(false)
        pathTask = Task { @MainActor in
            await figure.takeOff()
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.8)) { flight = .along(path[0]) }
            guard await gamePause(0.8) else { return }
            LumiSounds.shared.play(.wusch, volume: 0.6)
            for point in path.dropFirst() {
                withAnimation(.linear(duration: 0.14)) { flight = .along(point) }
                guard await gamePause(0.13) else { return }
            }
            withAnimation(.easeInOut(duration: 1.1)) { flight = .home }
            guard await gamePause(1.1) else { return }
            figure.endTravel()
            figure.setAllowsTouches(true)
            isFollowingPath = false
            pathTask = nil
            guard await gamePause(0.6), game == .malweg else { return }
            say("malweg_fertig")
        }
    }

    private func stopFollowingPath() {
        guard isFollowingPath else { return }
        pathTask?.cancel()
        pathTask = nil
        isFollowingPath = false
        withAnimation(.easeInOut(duration: 0.6)) { flight = .home }
        activeFigure3D?.endTravel()
        activeFigure3D?.setAllowsTouches(step == .awake)
    }

    /// Anzeige der Gesprächsart, Pause, und die Flächen zum Antippen
    private func talkControls(for model: AwakeLumiModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TalkStatusPill(model: model) {
                pauseTalking()
            }
            .padding(.leading, 16)
            .padding(.top, place == .baumhaus ? 8 : 80)

            Spacer(minLength: 0)

            if model.mode == .talking, let conversation = model.conversation {
                VStack(spacing: 10) {
                    if TalkModeStore.shared.showsTestPhrases {
                        TestPhraseBar(conversation: conversation)
                    }
                    if conversation.mode.usesTapInput, place != .maerchendorf {
                        TapTalkBar(conversation: conversation)
                            .padding(.horizontal, 16)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, bottomInsetAboveWorldControls)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Platz über den Knöpfen der jeweiligen Welt
    private var bottomInsetAboveWorldControls: CGFloat {
        switch place {
        case .baumhaus: 146
        case .geheimesBaumhaus, .maerchendorf, .fluesterwald, .wolkenland: 24
        }
    }

    /// Gespräch beenden, Lumi bleibt wach. „Reden“ beginnt ein neues.
    private func pauseTalking() {
        stopAwakeModel()
        keepAwake()
    }

    /// Startmenü und Spiele nur, solange weder eine Geschichte läuft noch Lumi einschläft oder Eltern gebraucht werden.
    private var showsWorldControls: Bool {
        guard let mode = awakeModel?.mode else { return true }
        return mode == .waiting || mode == .talking
    }

    /// Mit 3D-Figur beginnt das Gespräch erst auf „Reden“ oder beim Betreten einer Welt.
    private var talksOnlyWhenAsked: Bool {
        activeFigure3D != nil && DebugLaunchOptions.realtimeDemoScene == nil
    }

    /// Gespräch beginnen oder Lumi etwas sagen lassen. `opening` ist Lumis erster Satz, falls das Gespräch erst beginnt.
    private func startTalking(opening: String? = nil, note: LumiNote? = nil) {
        endGreeting()
        idleSleepTask?.cancel()
        guard let model = awakeModel else {
            let model = makeAwakeModel()
            awakeModel = model
            Task { await model.begin(opening: opening, note: note) }
            return
        }
        if model.mode == .talking {
            if let note {
                model.tell(note)
            }
        } else if model.mode == .waiting {
            Task { await model.begin(opening: opening, note: note) }
        }
    }

    /// Lumi sagt etwas zu einer Entdeckung. Im Gespräch gehört es dazu, sonst erzählt sie es einfach so, ohne Mikrofon.
    private func say(_ moment: String) {
        keepAwake()
        guard let sentence = LumiScript.bundled.moment(moment) else { return }
        if let awakeModel, awakeModel.mode == .talking {
            awakeModel.tell(LumiNote(text: "Das Kind hat gerade etwas entdeckt. Sag dazu kurz und sinngemäß: „\(sentence)“", kind: .say(sentence)))
        } else if awakeModel == nil {
            narrate([sentence])
        }
    }

    /// Ein Fundstück kommt ins Regal im Baumhaus.
    private func bringHome(_ souvenir: LumiSouvenir) {
        guard shelf.add(souvenir) else { return }
        Task { @MainActor in
            // Erst darf Lumi zu Ende staunen.
            try? await Task.sleep(for: .seconds(4.5))
            guard step == .awake, !isTraveling else { return }
            LumiSounds.shared.play(souvenir.sound, volume: 0.6)
            withAnimation(.spring(duration: 0.8, bounce: 0.35)) { freshSouvenir = souvenir }
            say("andenken_neu")
            try? await Task.sleep(for: .seconds(4))
            withAnimation(.easeInOut(duration: 0.7)) { freshSouvenir = nil }
        }
    }

    private func worldEvent(_ event: LumiWorldEvent) {
        switch event {
        case .cloudCollected(let count):
            engine.puppetDirector.behave(count >= 3 ? .freudensprung : .kichern)
        case .leafLifted(let frog):
            engine.puppetDirector.behave(frog ? .staunen : .kichern)
        case .fairyTale:
            engine.puppetDirector.behave(.nachdenken)
        case .telescope:
            engine.puppetDirector.behave(.staunen)
        }
        keepAwake()
        let note = LumiNote(text: event.note, kind: .world(event))
        if let awakeModel, awakeModel.mode == .talking {
            awakeModel.tell(note)
        } else if case .fairyTale = event, TalkModeStore.shared.mode != .prepared {
            // Ein frei erfundenes Märchen braucht das Sprachmodell oder die Verbindung.
            startTalking(note: note)
        } else {
            narrate(LumiScript.bundled.sentences(for: event))
        }
    }

    /// Lumi fliegt los, die Kulisse wechselt, sie landet in der neuen Welt und sagt, wo ihr seid.
    /// Im Baumhaus fliegt sie durch das runde Fenster hinaus in die Ferne (und kommt dort auch wieder herein).
    private func travel(to destination: LumiPlace) {
        guard destination != place, !isTraveling else { return }
        endGreeting()
        stopFollowingPath()
        game = nil
        travelTask?.cancel()
        idleSleepTask?.cancel()
        let origin = place
        let figure = activeFigure3D
        isTraveling = true
        figure?.setAllowsTouches(false)
        travelTask = Task { @MainActor in
            defer {
                if Task.isCancelled { resetFlight() }
            }
            if let figure, !reduceMotion {
                // Abheben, umdrehen (Rücken zum Kind) und wegfliegen
                await figure.takeOff()
                guard !Task.isCancelled else { return }
                figure.turn(by: .pi)
                if origin == .baumhaus {
                    withAnimation(.easeInOut(duration: 1.5)) { flight = .atWindow }
                    try? await Task.sleep(for: .seconds(1.5))
                    guard !Task.isCancelled else { return }
                    isBehindWall = true
                    withAnimation(.easeIn(duration: 1.3)) { flight = .outside }
                    try? await Task.sleep(for: .seconds(1.0))
                } else {
                    withAnimation(.easeIn(duration: 1.8)) { flight = .farSky(arriving: false) }
                    try? await Task.sleep(for: .seconds(1.5))
                }
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.35)) { isLumiVisible = false }
                try? await Task.sleep(for: .seconds(0.4))
                guard !Task.isCancelled else { return }
            }

            // Neue Kulisse; Lumi dreht sich (unsichtbar) wieder nach vorn
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.0)) {
                place = destination
            }
            engine.puppetDirector.light(treeHouseLighting)

            if let figure, !reduceMotion {
                figure.turn(by: -.pi)
                isBehindWall = destination == .baumhaus
                flight = destination == .baumhaus ? .outside : .farSky(arriving: true)
                try? await Task.sleep(for: .seconds(1.0))
                guard !Task.isCancelled else { return }
                withAnimation(.easeIn(duration: 0.3)) { isLumiVisible = true }
                if destination == .baumhaus {
                    await flyInThroughWindow()
                } else {
                    withAnimation(.easeOut(duration: 1.9)) { flight = .home }
                    try? await Task.sleep(for: .seconds(1.9))
                }
                guard !Task.isCancelled else { return }
                figure.endTravel()
            } else {
                figure?.endTravel()
            }
            isTraveling = false
            figure?.setAllowsTouches(step == .awake)
            arrived(at: destination)
        }
    }

    /// Von draußen durchs Fenster herein, dann vor ans Kind
    private func flyInThroughWindow() async {
        withAnimation(.easeOut(duration: 1.4)) { flight = .atWindow }
        try? await Task.sleep(for: .seconds(1.4))
        guard !Task.isCancelled else { return }
        isBehindWall = false
        withAnimation(.easeInOut(duration: 1.4)) { flight = .home }
        try? await Task.sleep(for: .seconds(1.4))
    }

    // MARK: - Startfilm

    /// Der Film läuft, während die 3D-Lumi lädt. Danach kommt sie im Baumhaus durchs Fenster geflogen.
    private func playOpening(_ opening: LumiOpening) {
        guard openingTask == nil else { return }
        startMusic = opening
        step = .awake
        isTraveling = true
        engine.loop(.idleLoop)
        openingTask = Task { @MainActor in
            opening.start()
            // Schon während des Films abheben, damit sie am Ende fliegend hereinkommt
            let deadline = Date.now.addingTimeInterval(LumiOpening.filmSeconds(introduces: opening.introduces) + Self.openingPatienceSeconds)
            while activeFigure3D?.isShown == false, Date.now < deadline {
                try? await Task.sleep(for: .milliseconds(100))
            }
            let figure = activeFigure3D.flatMap { $0.isShown ? $0 : nil }
            if let figure {
                await figure.takeOff()
                isBehindWall = true
                flight = .outside
            }
            while opening.phase == .playing {
                try? await Task.sleep(for: .milliseconds(50))
            }
            // Das Fensterlicht deckt den Wechsel ganz ab.
            try? await Task.sleep(for: .milliseconds(450))
            opening.reveal()

            guard let figure, coordinator.isLumiAwake else {
                // Keine 3D-Figur: wie bisher schläft Lumi, bis das Kind sie weckt (nie von selbst zuhören).
                resetFlight()
                coordinator.isLumiAwake = false
                try? await Task.sleep(for: .seconds(LumiOpening.revealSeconds))
                coordinator.opening = nil
                return
            }
            await flyInThroughWindow()
            coordinator.opening = nil
            guard coordinator.isLumiAwake else { return }
            figure.endTravel()
            isTraveling = false
            figure.setAllowsTouches(true)
            keepAwake()
            // Erst landen, dann winken und etwas erzählen
            try? await Task.sleep(for: .seconds(1.3))
            guard coordinator.isLumiAwake, awakeModel == nil, !isTraveling, scenePhase == .active else { return }
            engine.puppetDirector.wakeUp()
            opening.lowerMusic()
            narrate(LumiStartGreeting.sentencesAfterLanding(opening))
        }
    }

    private func narrate(_ sentences: [String]) {
        narrator?.stop()
        let narrator = LumiNarrator(director: engine.puppetDirector)
        self.narrator = narrator
        narrator.say(sentences)
    }

    /// Gespräch, Reise, Elternbereich oder Schlaf: Begrüßung und Melodie enden.
    private func endGreeting() {
        narrator?.stop()
        narrator = nil
        startMusic?.fadeOutMusic()
        startMusic = nil
    }

    /// Lumi wurde geweckt: „Huhu, Mia!“
    private func greetAfterWaking() {
        guard talksOnlyWhenAsked, awakeModel == nil, coordinator.isLumiAwake else { return }
        narrate([LumiNames.bundled.hello(LumiStartGreeting.childName(in: LocalMemoryStore(context: modelContext)))])
    }

    /// So lange bleibt nach dem Film das warme Licht stehen, falls die 3D-Lumi noch lädt.
    static let openingPatienceSeconds: TimeInterval = 3

    /// Die KI möchte mit dem Kind verreisen (Werkzeug `lumi_welt`). Liefert die Rückmeldung für die KI.
    private func requestTravel(to destination: LumiPlace) -> String {
        guard activeFigure3D != nil, step == .awake else {
            return "Verreisen geht gerade nicht, ihr bleibt hier. Sag es dem Kind freundlich und spielt hier weiter."
        }
        guard !isTraveling else {
            return "Ihr fliegt gerade schon. Warte auf den Hinweis beim Ankommen."
        }
        guard destination != place else {
            return "Ihr seid schon \(destination.herePhrase). Spielt hier weiter."
        }
        room.showsShelf = false
        travel(to: destination)
        return "Ihr fliegt jetzt \(destination.destinationPhrase). Sag höchstens einen kurzen Satz; beim Ankommen bekommst du einen Hinweis und erzählst dann, wo ihr seid."
    }

    /// Lumi sagt, wo ihr gelandet seid und was man hier machen kann.
    private func arrived(at destination: LumiPlace) {
        if awakeModel?.mode == .talking {
            awakeModel?.tell(destination.announcement)
        } else if destination == .baumhaus {
            // Zu Hause wartet Lumi auf die Laterne oder ein Reisebild.
            keepAwake()
        } else {
            // Ohne Gespräch erzählt Lumi nur, wo ihr seid. Das Mikrofon geht erst an, wenn das Kind „Reden“ antippt.
            keepAwake()
            narrate([destination.welcome])
        }
    }

    /// Reise abgebrochen (Lumi schläft ein, Bühne verlassen): Lumi wieder normal an ihrem Platz.
    private func resetFlight() {
        if isTraveling {
            activeFigure3D?.endTravel()
        }
        flight = .home
        isBehindWall = false
        isLumiVisible = true
        isTraveling = false
    }

    /// Nur für Tests und Aufnahmen: `-LUMITour` fliegt nacheinander durch alle Welten.
    private func startDebugTourIfRequested() {
        guard let interval = DebugLaunchOptions.tourInterval, tourTask == nil, activeFigure3D != nil else { return }
        tourTask = Task { @MainActor in
            let route: [LumiPlace] = [.wolkenland, .baumhaus, .fluesterwald, .maerchendorf, .geheimesBaumhaus, .baumhaus]
            for destination in route {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { return }
                travel(to: destination)
                while isTraveling, !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
        }
    }

    /// Ohne Gespräch schläft Lumi nach einer Weile im Baumhaus von selbst ein.
    private func keepAwake() {
        idleSleepTask?.cancel()
        guard talksOnlyWhenAsked, step == .awake else { return }
        idleSleepTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.idleSleepSeconds))
            guard !Task.isCancelled, awakeModel == nil, !room.showsShelf else { return }
            coordinator.isLumiAwake = false
        }
    }

    /// So lange wartet Lumi ohne Gespräch auf dem Startbildschirm, bevor sie wieder einschläft.
    static let idleSleepSeconds: TimeInterval = 180

    // MARK: - Lumis Laterne & VoiceOver

    private var lanternState: LanternState {
        guard let awakeModel else { return .quiet }
        switch awakeModel.mode {
        case .talking:
            guard let conversation = awakeModel.conversation, conversation.phase == .live || conversation.phase == .closing else {
                return .quiet
            }
            switch conversation.activity {
            case .listening: return .listening
            case .childSpeaking: return .hearingChild
            case .lumiThinking: return .quiet
            case .lumiSpeaking: return .speaking
            }
        case .story:
            return .listening
        case .waiting, .parentNeeded, .asleep:
            return .quiet
        }
    }

    private var stageAccessibilityLabel: String {
        if step == .sleeping {
            return "Pssst, Lumi schläft."
        }
        if let awakeModel {
            switch awakeModel.mode {
            case .story(let story):
                return "Lumi erzählt die Nest-Geschichte \(story.title)."
            case .talking:
                if let line = awakeModel.conversation?.lumiLine, !line.isEmpty {
                    return "Lumi sagt: \(line)"
                }
                return "Lumi hört dir zu. Sprich einfach mit ihr."
            case .waiting, .parentNeeded, .asleep:
                break
            }
        }
        return "Lumi, die kleine Eule mit ihrer Laterne"
    }

    // MARK: - Ablauf

    private func handleTap() {
        switch step {
        case .sleeping:
            if isFigureReady {
                wake()
            } else if !wakeIsWaiting {
                // Vorher sprang Lumi vom Schlafbild direkt in die wache Figur.
                wakeIsWaiting = true
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
        case .glowing, .blooming, .revealing:
            // Ungeduldige Kinder: Sequenz sofort beenden, Lumi stellt sich gleich vor.
            wakeTask?.cancel()
            wakeTask = nil
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.4)) {
                step = .awake
            }
            if engine.phase == .oneShot(.wakeUp) || engine.phase == .preparing {
                engine.skipOneShot()
            }
        case .awake:
            if let awakeModel {
                // Eine durch einen Anruf o. Ä. angehaltene Geschichte läuft mit einer Berührung weiter.
                awakeModel.resumeStoryIfPaused()
            } else {
                // Lumis Vorstellung überspringen
                engine.skipOneShot()
            }
        }
    }

    /// Startet die Aufwach-Sequenz. Video und Lichtablauf starten gleichzeitig:
    /// `wake_up.mp4` zeigt zuerst Lumi mit geschlossenen Augen und öffnet sie erst,
    /// wenn das Licht sich gelegt hat (siehe `WakeTimeline.eyesClosedHoldInClip`).
    private func wake() {
        guard step == .sleeping else { return }
        wokeInDaylight = TreeHouse.isDaytimeNow
        coordinator.isLumiAwake = true
        engine.wakeUp()

        let timeline = WakeTimeline.forReducedMotion(reduceMotion)
        wakeTask?.cancel()
        wakeTask = Task { @MainActor in
            var elapsed: TimeInterval = 0
            for cue in timeline.cues {
                if cue.start > elapsed {
                    try? await Task.sleep(for: .seconds(cue.start - elapsed))
                    elapsed = cue.start
                }
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: cue.transition)) {
                    step = cue.step
                }
            }
            let remaining = timeline.settledAt - elapsed
            if remaining > 0 {
                try? await Task.sleep(for: .seconds(remaining))
            }
            guard !Task.isCancelled else { return }
            step = .awake
            wakeTask = nil
            greetAfterWaking()
        }
    }

    /// Sobald Lumi wach ist und sich vorgestellt hat, beginnt das Gespräch von selbst.
    /// Mit 3D-Figur wartet Lumi überall auf „Reden“: Das Mikrofon geht nie von selbst an.
    private func beginTalkingIfReady() {
        guard isReadyToTalk, coordinator.isLumiAwake, coordinator.opening == nil, awakeModel == nil else { return }
        if talksOnlyWhenAsked {
            // Nur die Bildschirmfotos in der CI (`-LUMISkipIntro -LUMIPlace …`) beginnen das Gespräch ohne Tipp.
            if DebugLaunchOptions.skipsIntro, place != .baumhaus {
                startTalking(note: place.arrival)
            } else {
                keepAwake()
            }
            return
        }
        let model = makeAwakeModel()
        awakeModel = model
        Task {
            await model.begin()
        }
    }

    private func makeAwakeModel() -> AwakeLumiModel {
        let model = AwakeLumiModel(
            store: LocalMemoryStore(context: modelContext),
            video: engine,
            realtimeMode: RealtimeMode.resolve()
        )
        model.place = place
        model.onFallAsleep = {
            coordinator.isLumiAwake = false
        }
        model.onTravel = { destination in
            requestTravel(to: destination)
        }
        return model
    }

    private func stopAwakeModel() {
        awakeModel?.stop()
        awakeModel = nil
    }

    /// Unsichtbares Eltern-Feld: Gespräch oder Geschichte enden, Lumi schläft, dann kommt die Rechenaufgabe.
    private func openParentArea() {
        wakeIsWaiting = false
        endGreeting()
        stopAwakeModel()
        coordinator.isLumiAwake = false
        coordinator.open(.parentalGate)
    }

    /// Nur DEBUG/CI: `-LUMIAutoWake` weckt Lumi nach 1 s, `-LUMIWakeStep <phase>` friert eine Phase ein.
    private func runDebugWakeIfRequested() {
        guard !didRunDebugWake else { return }
        if let frozenStep = DebugLaunchOptions.frozenWakeStep {
            didRunDebugWake = true
            step = frozenStep
            if frozenStep >= .blooming {
                engine.play(.wakeUp, thenLoop: .idleLoop)
            }
        } else if DebugLaunchOptions.autoWake {
            didRunDebugWake = true
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                // Wie ein ungeduldiges Kind: auch dann, wenn die Figur noch lädt
                handleTap()
            }
        }
    }
}

// MARK: - Layout

/// Größe und Lage von Lumis Bühne: beim Schlafen ein ruhiges Bild oben mit Text darunter,
/// wach füllt Lumi den ganzen Bildschirm (die Videoränder verschmelzen mit dem Hintergrund).
struct StageLayout: Equatable {
    /// So viel breiter als der Bildschirm ist das wache Video. Lumi bleibt auch mit ausgebreiteten Flügeln ganz sichtbar.
    static let fullscreenWidthFactor: CGFloat = 1.18
    static let sleepingMaxSide: CGFloat = 360
    static let sleepingTopInset: CGFloat = 8
    static let captionSpacing: CGFloat = 28

    let stageSide: CGFloat
    let stageCenterY: CGFloat
    let captionTop: CGFloat

    init(size: CGSize, isFullscreen: Bool) {
        let sleepingSide = max(0, min(Self.sleepingMaxSide, size.width - 2 * LumiMetrics.screenPadding))
        captionTop = Self.sleepingTopInset + sleepingSide + Self.captionSpacing
        if isFullscreen {
            stageSide = size.width * Self.fullscreenWidthFactor
            stageCenterY = size.height * 0.5
        } else {
            stageSide = sleepingSide
            stageCenterY = Self.sleepingTopInset + sleepingSide / 2
        }
    }
}

/// Heller, warmer Hintergrund im Ton des Videos (gemessen im Clip), über den ganzen Bildschirm.
struct LumiDaylightBackdrop: View {
    var body: some View {
        GeometryReader { geometry in
            let radius = max(geometry.size.width, geometry.size.height) * 0.62
            RadialGradient(
                gradient: Gradient(stops: [
                    .init(color: Color(hex: 0xF6E4CB), location: 0),
                    .init(color: Color(hex: 0xEDD9C1), location: 0.45),
                    .init(color: Color(hex: 0xE3CEB7), location: 0.75),
                    .init(color: Color(hex: 0xD9C3AC), location: 1)
                ]),
                center: .center,
                startRadius: 0,
                endRadius: radius
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Bühne

/// Lumis Bühne: Schlafbild, Video und das Licht der Laterne an derselben Stelle,
/// damit Lumi beim Aufwachen nicht springt.
struct LumiWakeStage: View {
    let step: WakeStep
    let player: AVPlayer
    var lantern: LanternState = .quiet
    /// Lumis Rive-Figur. Ist sie da, ersetzt sie Schlafbild, Video und Laternenschein:
    /// Sie schläft, wacht auf und leuchtet selbst.
    var puppet: LumiRivePuppet?

    /// Mitte der Laterne im quadratischen Video (gemessen im Clip)
    static let videoLanternCenter = UnitPoint(x: 0.5, y: 0.58)

    /// Mitte der Laterne im Schlafbild, umgerechnet auf die quadratische Bühne
    private static var paintingLanternCenter: UnitPoint {
        let ratio = SleepingLumiPainting.aspectRatio
        let inset = (1 - ratio) / 2
        let lantern = SleepingLumiPainting.lanternCenter
        return UnitPoint(x: inset + lantern.x * ratio, y: lantern.y)
    }

    var body: some View {
        ZStack {
            if let puppet {
                LumiPuppetView(puppet: puppet)
            } else {
                LumiStageView(player: player, framed: false)
                    .opacity(step.videoOpacity)

                LanternGlowView(state: lantern, center: Self.videoLanternCenter)
                    .opacity(step == .awake ? 1 : 0)

                SleepingLumiPainting(lanternGlow: step.lanternGlow)
                    .opacity(step.paintingOpacity)
            }

            bloomLight
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// Licht, das aus der Laterne strömt und Lumi kurz ganz einhüllt.
    private var bloomLight: some View {
        GeometryReader { geometry in
            let side = geometry.size.width
            let center = step <= .blooming ? Self.paintingLanternCenter : Self.videoLanternCenter
            Circle()
                .fill(
                    RadialGradient(
                        gradient: Gradient(stops: [
                            .init(color: Color(hex: 0xFFF7E8), location: 0),
                            .init(color: Color(hex: 0xF8E9D2).opacity(0.97), location: 0.45),
                            .init(color: Color(hex: 0xF1DCC0).opacity(0), location: 1)
                        ]),
                        center: .center,
                        startRadius: 0,
                        endRadius: side
                    )
                )
                .frame(width: side * 2, height: side * 2)
                .scaleEffect(step >= .blooming ? 1 : 0.12)
                .position(x: center.x * side, y: center.y * side)
                .opacity(step.bloom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Was Lumis Laterne gerade zeigt. Ersetzt jede Text-Anzeige wie „Lumi hört zu“.
enum LanternState: Equatable {
    /// Kein Gespräch
    case quiet
    /// Lumi wartet und hört zu: ganz sanfter Schein
    case listening
    /// Das Kind spricht: die Laterne wird ruhig heller
    case hearingChild
    /// Lumi spricht: die Laterne atmet warm im Sprechrhythmus
    case speaking

    var baseOpacity: Double {
        switch self {
        case .quiet: 0
        case .listening: 0.22
        case .hearingChild: 0.55
        case .speaking: 0.35
        }
    }

    var pulses: Bool {
        self == .speaking
    }
}

/// Warmer Schein über der Laterne im Video.
struct LanternGlowView: View {
    let state: LanternState
    let center: UnitPoint

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Dauer eines Atemzugs der Laterne, während Lumi spricht
    private static let breathSeconds = 1.1

    var body: some View {
        GeometryReader { geometry in
            let side = geometry.size.width
            let pulses = state.pulses && !reduceMotion
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !pulses)) { context in
                let phase = context.date.timeIntervalSinceReferenceDate * 2 * .pi / Self.breathSeconds
                let breath = pulses ? 0.5 + 0.5 * sin(phase) : 0
                Circle()
                    .fill(
                        RadialGradient(
                            gradient: Gradient(stops: [
                                .init(color: Color(hex: 0xFFF1C9), location: 0),
                                .init(color: LumiColor.lumiGold.opacity(0.55), location: 0.4),
                                .init(color: LumiColor.lumiAmber.opacity(0), location: 1)
                            ]),
                            center: .center,
                            startRadius: 0,
                            endRadius: side * 0.21
                        )
                    )
                    .frame(width: side * 0.42, height: side * 0.42)
                    .position(x: center.x * side, y: center.y * side)
                    .blendMode(.screen)
                    .opacity(state.baseOpacity + breath * 0.4)
            }
        }
        .animation(.easeInOut(duration: 0.5), value: state)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Elternzugang

/// Unsichtbares Feld oben rechts: 3 Sekunden gedrückt halten öffnet die Rechenaufgabe vor dem Elternbereich.
/// Während des Drückens erscheint ein kleines Schloss, damit Eltern sehen, dass es funktioniert.
struct HiddenParentCorner: View {
    let onUnlock: () -> Void

    static let holdSeconds: Double = 3
    static let side: CGFloat = 76

    @State private var isPressing = false

    var body: some View {
        ZStack {
            Color.clear
            Image(systemName: "lock.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(LumiColor.lumiAmber.opacity(0.7))
                .opacity(isPressing ? 1 : 0)
                .animation(.easeIn(duration: Self.holdSeconds * 0.8), value: isPressing)
        }
        .frame(width: Self.side, height: Self.side)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: Self.holdSeconds) {
            isPressing = false
            onUnlock()
        } onPressingChanged: { pressing in
            isPressing = pressing
        }
        .accessibilityElement()
        .accessibilityLabel("Elternbereich")
        .accessibilityHint("Für Erwachsene. Drei Sekunden gedrückt halten.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            onUnlock()
        }
    }
}

#Preview {
    RootView()
        .environment(AppCoordinator())
        .environment(LumiVideoEngine())
        .preferredColorScheme(.dark)
}
