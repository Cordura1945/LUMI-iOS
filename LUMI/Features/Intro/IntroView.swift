import SwiftUI

/// Start-Screen: Lumi begrüßt das Kind, Antippen überspringt das Intro,
/// danach erscheinen die leuchtenden Glas-Knöpfe des Hauptmenüs.
struct IntroView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(LumiVideoEngine.self) private var engine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if coordinator.isLumiAwake {
            awakeContent
        } else {
            SleepingLumiView {
                wakeLumi()
            }
            .transition(.opacity)
        }
    }

    private func wakeLumi() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.8)) {
            coordinator.isLumiAwake = true
        }
        engine.startIntroIfNeeded()
    }

    private var awakeContent: some View {
        let showsMenu = engine.hasFinishedOneShot

        return ZStack {
            NightSkyBackground()
                .ignoresSafeArea()

            VStack(spacing: 0) {
                LumiStageView(player: engine.player)
                    .frame(maxWidth: 360)
                    .padding(.top, 8)
                    .accessibilityAction(named: "Intro überspringen") {
                        engine.skipOneShot()
                    }

                Text("Lumi")
                    .font(LumiFont.fraunces(40, weight: .semibold, relativeTo: .largeTitle))
                    .foregroundStyle(LumiColor.lumiGold)
                    .padding(.top, 20)
                    .opacity(showsMenu ? 1 : 0)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.6), value: showsMenu)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: LumiMetrics.buttonSpacing)

                MainMenuView(isVisible: showsMenu) { route in
                    coordinator.open(route)
                }
            }
            .padding(.horizontal, LumiMetrics.screenPadding)
            .padding(.bottom, 16)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            engine.skipOneShot()
        }
        .onAppear {
            engine.startIntroIfNeeded()
        }
        .transition(.opacity)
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
