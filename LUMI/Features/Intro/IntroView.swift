import AVFoundation
import SwiftUI

/// Start-Screen mit Start-Ritual: Lumi schläft. Eine sanfte Berührung weckt sie in einer ruhigen
/// Sequenz (Laterne leuchtet, Himmel wird hell, Augen gehen auf), danach stellt sie sich vor
/// und die leuchtenden Glas-Knöpfe des Hauptmenüs erscheinen.
struct IntroView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(LumiVideoEngine.self) private var engine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: WakeStep = .sleeping
    @State private var wakeTask: Task<Void, Never>?
    @State private var didRunDebugWake = false

    var body: some View {
        let showsMenu = step == .awake && engine.hasFinishedOneShot

        ZStack {
            NightSkyBackground(starVisibility: step.starVisibility)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                LumiWakeStage(step: step, player: engine.player)
                    .frame(maxWidth: 360)
                    .padding(.top, 8)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(step == .sleeping ? "Pssst, Lumi schläft." : "Lumi, die kleine Eule mit ihrer Laterne")
                    .accessibilityHint(step == .sleeping ? "Doppelt tippen, um Lumi zu wecken." : "Doppelt tippen überspringt Lumis Vorstellung.")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction {
                        handleTap()
                    }

                ZStack(alignment: .top) {
                    SleepCaption()
                        .padding(.top, 28)
                        .opacity(step.sleepTextOpacity)

                    VStack(spacing: 0) {
                        Text("Lumi")
                            .font(LumiFont.fraunces(40, weight: .semibold, relativeTo: .largeTitle))
                            .foregroundStyle(LumiColor.lumiGold)
                            .shadow(color: LumiColor.nightSkyDeep.opacity(0.55), radius: 6)
                            .padding(.top, 20)
                            .opacity(showsMenu ? 1 : 0)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: showsMenu)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityHidden(!showsMenu)

                        Spacer(minLength: LumiMetrics.buttonSpacing)

                        MainMenuView(isVisible: showsMenu) { route in
                            coordinator.open(route)
                        }
                    }
                }
            }
            .padding(.horizontal, LumiMetrics.screenPadding)
            .padding(.bottom, 16)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            handleTap()
        }
        .onAppear {
            if coordinator.isLumiAwake {
                // Zurück aus einem Menüpunkt oder Direktstart ohne Schlaf-Screen
                if step != .awake {
                    step = .awake
                }
                engine.startIntroIfNeeded()
            } else {
                runDebugWakeIfRequested()
            }
        }
        .onChange(of: coordinator.isLumiAwake) { _, isAwake in
            // Nach einer Gute-Nacht-Geschichte schläft Lumi wieder ein.
            guard !isAwake else { return }
            wakeTask?.cancel()
            wakeTask = nil
            step = .sleeping
        }
        .onDisappear {
            wakeTask?.cancel()
            wakeTask = nil
            if coordinator.isLumiAwake {
                step = .awake
            }
        }
    }

    private func handleTap() {
        switch step {
        case .sleeping:
            wake()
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
            engine.skipOneShot()
        }
    }

    /// Startet die Aufwach-Sequenz. Video und Lichtablauf starten gleichzeitig:
    /// `wake_up.mp4` zeigt zuerst Lumi mit geschlossenen Augen und öffnet sie erst,
    /// wenn das Licht sich gelegt hat (siehe `WakeTimeline.eyesClosedHoldInClip`).
    private func wake() {
        guard step == .sleeping else { return }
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
        }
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
                wake()
            }
        }
    }
}

/// Lumis Bühne auf dem Start-Screen: Schlafbild, Video und das Licht der Laterne an derselben Stelle,
/// damit Lumi beim Aufwachen nicht springt.
struct LumiWakeStage: View {
    let step: WakeStep
    let player: AVPlayer

    /// Mitte der Laterne im quadratischen Video (gemessen im Clip)
    private static let videoLanternCenter = UnitPoint(x: 0.5, y: 0.58)

    /// Mitte der Laterne im Schlafbild, umgerechnet auf die quadratische Bühne
    private static var paintingLanternCenter: UnitPoint {
        let ratio = SleepingLumiPainting.aspectRatio
        let inset = (1 - ratio) / 2
        let lantern = SleepingLumiPainting.lanternCenter
        return UnitPoint(x: inset + lantern.x * ratio, y: lantern.y)
    }

    var body: some View {
        ZStack {
            LumiStageView(player: player, framed: false)
                .opacity(step.videoOpacity)

            SleepingLumiPainting(lanternGlow: step.lanternGlow)
                .opacity(step.paintingOpacity)

            bloomLight
        }
        .aspectRatio(1, contentMode: .fit)
        .background { dawnLight }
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

    /// Warmes Laternenlicht hinter Lumi: oben hell, zum Menü hin wieder nachtblau.
    private var dawnLight: some View {
        GeometryReader { geometry in
            let side = geometry.size.width
            RadialGradient(
                gradient: Gradient(stops: [
                    .init(color: Color(hex: 0xF4E4CC), location: 0),
                    .init(color: Color(hex: 0xE6D2B8), location: 0.45),
                    .init(color: Color(hex: 0xE2C29A).opacity(0.85), location: 0.56),
                    .init(color: LumiColor.lumiAmber.opacity(0.22), location: 0.78),
                    .init(color: LumiColor.lumiAmber.opacity(0), location: 1)
                ]),
                center: .center,
                startRadius: 0,
                endRadius: side
            )
            .frame(width: side * 2, height: side * 2)
            .position(x: side / 2, y: side / 2)
            .opacity(step.dawn)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Hauptmenü: zwei große Kinder-Knöpfe und ein kleinerer Eltern-Knopf (immer ≥ 60 pt).
struct MainMenuView: View {
    let isVisible: Bool
    let onSelect: (AppCoordinator.Route) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(isVisible: Bool, onSelect: @escaping (AppCoordinator.Route) -> Void) {
        self.isVisible = isVisible
        self.onSelect = onSelect
    }

    private struct Entry: Identifiable {
        let route: AppCoordinator.Route
        let title: String
        let size: GlowingGlassButton.Size
        let hint: String
        var id: AppCoordinator.Route { route }
    }

    private let entries: [Entry] = [
        Entry(route: .nest, title: "Sprechen", size: .primary, hint: "Mit Lumi sprechen"),
        Entry(route: .offlineStories, title: "Geschichten", size: .primary, hint: "Gute-Nacht-Geschichten anhören"),
        Entry(route: .parentalGate, title: "Eltern", size: .secondary, hint: "Bereich für Erwachsene")
    ]

    var body: some View {
        VStack(spacing: LumiMetrics.buttonSpacing) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                GlowingGlassButton(
                    title: entry.title,
                    systemImage: entry.route.systemImage,
                    size: entry.size,
                    accessibilityHint: entry.hint
                ) {
                    onSelect(entry.route)
                }
                .padding(.horizontal, entry.size == .secondary ? 56 : 0)
                .opacity(isVisible ? 1 : 0)
                .offset(y: isVisible || reduceMotion ? 0 : 24)
                .animation(
                    reduceMotion ? .easeOut(duration: 0.3) : .spring(response: 0.6, dampingFraction: 0.85).delay(Double(index) * 0.15),
                    value: isVisible
                )
            }
        }
        .allowsHitTesting(isVisible)
        .accessibilityHidden(!isVisible)
    }
}

#Preview {
    RootView()
        .environment(AppCoordinator())
        .environment(LumiVideoEngine())
        .preferredColorScheme(.dark)
}
