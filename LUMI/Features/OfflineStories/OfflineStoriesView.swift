import SwiftUI

/// Nest-Geschichten: drei fest eingebaute Gute-Nacht-Geschichten, die ohne Internet funktionieren.
struct OfflineStoriesView: View {
    private let catalog: StoryCatalog

    @Environment(AppCoordinator.self) private var coordinator
    @Environment(LumiVideoEngine.self) private var engine

    init(catalog: StoryCatalog = .bundled) {
        self.catalog = catalog
    }

    var body: some View {
        ZStack {
            NightSkyBackground()
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    LumiScreenHeader(
                        title: "Nest-Geschichten",
                        subtitle: "Such dir eine Gute-Nacht-Geschichte aus."
                    ) {
                        coordinator.goBack()
                    }

                    LumiStageView(player: engine.player, cornerRadius: 32)
                        .frame(maxWidth: 180)
                        .padding(.vertical, 4)

                    if catalog.stories.isEmpty {
                        Text("Lumi findet ihre Geschichten gerade nicht.")
                            .font(LumiFont.nunito(19, weight: .semibold))
                            .foregroundStyle(LumiColor.textMutedStar)
                            .multilineTextAlignment(.center)
                            .padding(.top, 24)
                    }

                    ForEach(catalog.stories) { story in
                        StoryCardButton(story: story) {
                            coordinator.openStory(id: story.id)
                        }
                    }
                }
                .padding(.horizontal, LumiMetrics.screenPadding)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear {
            engine.switchLoop(to: .idleLoop)
        }
    }
}

/// Große Glas-Karte für eine Geschichte (Symbol, Titel, Dauer). Deutlich über 60 pt hoch.
private struct StoryCardButton: View {
    let story: NestStory
    let action: () -> Void

    @State private var tapCount = 0

    var body: some View {
        let minutes = NestStory.displayMinutes(for: StoryDurationCache.duration(of: story))

        Button {
            tapCount += 1
            action()
        } label: {
            HStack(spacing: 16) {
                StorySymbolBadge(systemImage: story.systemImage, size: 64)

                VStack(alignment: .leading, spacing: 4) {
                    Text(story.title)
                        .font(LumiFont.fraunces(21, relativeTo: .title3))
                        .foregroundStyle(LumiColor.textWarmWhite)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(minutes) Min.")
                        .font(LumiFont.nunito(15, weight: .bold))
                        .foregroundStyle(LumiColor.textMutedStar)
                }

                Spacer(minLength: 4)

                Image(systemName: "play.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(LumiColor.lumiGold)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        }
        .buttonStyle(GlowingGlassButtonStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
        .accessibilityLabel("\(story.title), \(minutes) Minuten")
        .accessibilityHint(story.teaser)
    }
}

/// Rundes Symbol einer Geschichte mit warmem Laternenlicht.
struct StorySymbolBadge: View {
    let systemImage: String
    let size: CGFloat

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(LumiColor.lumiGold)
            .frame(width: size, height: size)
            .background {
                Circle().fill(
                    RadialGradient(
                        colors: [LumiColor.lumiAmber.opacity(0.35), LumiColor.nightSkySurface.opacity(0.9)],
                        center: .center,
                        startRadius: 2,
                        endRadius: size * 0.6
                    )
                )
            }
            .overlay(Circle().strokeBorder(LumiColor.lumiGold.opacity(0.35), lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

#Preview {
    OfflineStoriesView()
        .environment(AppCoordinator())
        .environment(LumiVideoEngine())
        .preferredColorScheme(.dark)
}
