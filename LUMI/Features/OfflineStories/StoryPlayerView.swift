import AVFoundation
import OSLog
import SwiftData
import SwiftUI

/// Spielt eine Nest-Geschichte ab: Lumi mit ruhiger Augen-zu-Schleife, Titelkarte auf Papier,
/// große Knöpfe für Abspielen/Pause und „ein Stück zurück“. Am Ende schläft Lumi ein.
struct StoryPlayerView: View {
    let storyID: String
    private let catalog: StoryCatalog

    @Environment(AppCoordinator.self) private var coordinator
    @Environment(LumiVideoEngine.self) private var engine
    @Environment(\.modelContext) private var modelContext
    @State private var model: StoryPlayerModel?

    private static let logger = Logger(subsystem: "de.lumi.app", category: "StoryPlayer")

    init(storyID: String, catalog: StoryCatalog = .bundled) {
        self.storyID = storyID
        self.catalog = catalog
    }

    var body: some View {
        ZStack {
            NightSkyBackground()
                .ignoresSafeArea()

            if let model {
                StoryPlayerContent(model: model, player: engine.player) {
                    coordinator.goBack()
                } onSleep: {
                    coordinator.sleepAfterStory()
                }
            } else if catalog.story(id: storyID) == nil {
                VStack(spacing: 24) {
                    LumiScreenHeader(title: "Nest-Geschichte") {
                        coordinator.goBack()
                    }
                    Text("Diese Geschichte ist gerade nicht da.")
                        .font(LumiFont.nunito(19, weight: .semibold))
                        .foregroundStyle(LumiColor.textMutedStar)
                    Spacer()
                }
                .padding(.horizontal, LumiMetrics.screenPadding)
            }
        }
        .onAppear(perform: prepare)
        .onDisappear {
            model?.stop()
            AudioSessionManager.endStoryPlayback()
        }
    }

    private func prepare() {
        engine.switchLoop(to: .idleLoop)
        guard model == nil, let story = catalog.story(id: storyID) else { return }
        AudioSessionManager.configureForStoryPlayback()

        let newModel = StoryPlayerModel(story: story, narrator: StoryNarratorFactory.makeNarrator(for: story))
        let childID = coordinator.activeChildID
        let context = modelContext
        newModel.onFirstPlay = { story in
            guard let childID else { return }
            do {
                try LocalMemoryStore(context: context).recordStoryListen(story, childID: childID)
            } catch {
                Self.logger.error("Geschichte nicht im Verlauf gespeichert: \(error.localizedDescription, privacy: .public)")
            }
        }
        model = newModel

        switch DebugLaunchOptions.storyDemoState {
        case .playing:
            newModel.play()
        case .finished:
            newModel.showFinishedState()
        case nil:
            break
        }
    }
}

private struct StoryPlayerContent: View {
    let model: StoryPlayerModel
    let player: AVPlayer
    let onBack: () -> Void
    let onSleep: () -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 22) {
                HStack {
                    Button(action: onBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(LumiColor.lumiGold)
                            .frame(width: LumiMetrics.minTouchTarget, height: LumiMetrics.minTouchTarget)
                    }
                    .buttonStyle(GlowingGlassButtonStyle(cornerRadius: LumiMetrics.minTouchTarget / 2))
                    .accessibilityLabel("Zurück zu den Geschichten")
                    Spacer()
                }
                .padding(.top, 8)

                LumiStageView(player: player, cornerRadius: 36)
                    .frame(maxWidth: 270)

                StoryTitleCard(story: model.story)

                StoryProgressBar(progress: model.progress)
                    .padding(.horizontal, 8)

                StoryControls(model: model)

                Text(statusText)
                    .font(LumiFont.nunito(15, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
                    .multilineTextAlignment(.center)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, LumiMetrics.screenPadding)
            .padding(.bottom, 16)

            if model.state == .finished {
                GoodnightOverlay(onBack: onBack, onSleep: onSleep)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 1.2), value: model.state == .finished)
    }

    private var statusText: String {
        var parts: [String] = []
        switch model.state {
        case .ready:
            parts.append("Tipp auf Abspielen.")
        case .playing, .paused:
            parts.append(model.remainingMinutes <= 1 ? "Gleich zu Ende." : "Noch etwa \(model.remainingMinutes) Minuten.")
        case .finished:
            break
        }
        if model.source == .systemVoice {
            parts.append("Vorlesestimme des iPhones")
        }
        return parts.joined(separator: " · ")
    }
}

/// Titel der Geschichte auf warmem Papier.
private struct StoryTitleCard: View {
    let story: NestStory

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        HStack(spacing: 14) {
            Image(systemName: story.systemImage)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(LumiColor.paperAccent)
                .accessibilityHidden(true)
            Text(story.title)
                .font(LumiFont.fraunces(23, relativeTo: .title2))
                .foregroundStyle(LumiColor.paperInk)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(PaperBackground(shape: shape))
        .overlay(shape.strokeBorder(LumiColor.lumiGold.opacity(0.5), lineWidth: 1))
        .shadow(color: LumiColor.lumiAmber.opacity(0.18), radius: 12)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Schmaler goldener Fortschrittsbalken mit kleinem Stern an der Spitze.
private struct StoryProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let filled = max(0, min(1, progress)) * width

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.12))
                    .frame(height: 8)
                Capsule()
                    .fill(LumiColor.glowBorder)
                    .frame(width: max(8, filled), height: 8)
                Image(systemName: "star.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(LumiColor.lumiGold)
                    .shadow(color: LumiColor.lumiAmber.opacity(0.6), radius: 6)
                    .offset(x: min(max(0, filled - 8), width - 16))
            }
            .frame(height: 20)
            .animation(.linear(duration: 0.5), value: progress)
        }
        .frame(height: 20)
        .accessibilityElement()
        .accessibilityLabel("Fortschritt")
        .accessibilityValue("\(Int((progress * 100).rounded())) Prozent")
    }
}

/// Große runde Knöpfe: „zurück“ (64 pt) und Abspielen/Pause (96 pt).
private struct StoryControls: View {
    let model: StoryPlayerModel

    @State private var tapCount = 0

    var body: some View {
        HStack(spacing: 28) {
            roundButton(
                systemImage: model.source == .recordedVoice ? "gobackward.15" : "backward.fill",
                size: 64,
                iconSize: 26,
                label: "Ein Stück zurück"
            ) {
                model.stepBack()
            }
            .disabled(!(model.state == .playing || model.state == .paused))
            .opacity(model.state == .playing || model.state == .paused ? 1 : 0.45)

            roundButton(
                systemImage: model.isPlaying ? "pause.fill" : "play.fill",
                size: 96,
                iconSize: 40,
                label: model.isPlaying ? "Pause" : "Abspielen"
            ) {
                model.togglePlayback()
            }

            // Platzhalter in Knopfgröße, damit Abspielen/Pause genau in der Mitte steht.
            Color.clear
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
    }

    private func roundButton(
        systemImage: String,
        size: CGFloat,
        iconSize: CGFloat,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            tapCount += 1
            action()
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(LumiColor.lumiGold)
                .frame(width: size, height: size)
        }
        .buttonStyle(GlowingGlassButtonStyle(cornerRadius: size / 2))
        .accessibilityLabel(label)
    }
}

/// Ende der Geschichte: Der Bildschirm wird dunkel, Lumi wünscht Gute Nacht und schläft nach kurzer Zeit ein.
private struct GoodnightOverlay: View {
    let onBack: () -> Void
    let onSleep: () -> Void

    /// So lange bleibt „Gute Nacht“ stehen, bevor Lumi einschläft.
    static let sleepDelay: Duration = .seconds(12)

    var body: some View {
        ZStack {
            LumiColor.nightSkyDeep.opacity(0.9)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                Spacer()

                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 60, weight: .bold))
                    .foregroundStyle(LumiColor.lumiGold)
                    .shadow(color: LumiColor.lumiAmber.opacity(0.4), radius: 18)
                    .accessibilityHidden(true)

                Text("Gute Nacht!")
                    .font(LumiFont.fraunces(38, relativeTo: .largeTitle))
                    .italic()
                    .foregroundStyle(LumiColor.lumiGold)
                    .accessibilityAddTraits(.isHeader)

                Text("Lumi kuschelt sich jetzt an ihre Laterne und schläft auch gleich ein.")
                    .font(LumiFont.nunito(19, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
                    .multilineTextAlignment(.center)

                Spacer()

                GlowingGlassButton(
                    title: "Andere Geschichte",
                    systemImage: "book.fill",
                    size: .secondary,
                    accessibilityHint: "Zurück zu den Nest-Geschichten"
                ) {
                    onBack()
                }
            }
            .padding(.horizontal, LumiMetrics.screenPadding)
            .padding(.bottom, 24)
        }
        .task {
            do {
                try await Task.sleep(for: Self.sleepDelay)
                onSleep()
            } catch {
                // Abgebrochen, weil das Kind schon weitergetippt hat.
            }
        }
    }
}
