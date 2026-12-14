import SwiftUI

/// Freundlicher Zwischen-Screen für Bereiche, die in späteren Modulen gebaut werden.
/// Wird ersetzt, sobald Live-Gespräch und Nest-Geschichten fertig sind.
struct UpcomingModuleView: View {
    let route: AppCoordinator.Route

    @Environment(AppCoordinator.self) private var coordinator

    init(route: AppCoordinator.Route) {
        self.route = route
    }

    var body: some View {
        ZStack {
            NightSkyBackground()
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                Image(systemName: route.systemImage)
                    .font(.system(size: 56, weight: .bold))
                    .foregroundStyle(LumiColor.lumiGold)
                    .shadow(color: LumiColor.lumiAmber.opacity(0.4), radius: 16)
                    .accessibilityHidden(true)

                Text(route.title)
                    .font(LumiFont.fraunces(34, relativeTo: .largeTitle))
                    .foregroundStyle(LumiColor.textWarmWhite)
                    .accessibilityAddTraits(.isHeader)

                Text("Lumi baut hier gerade noch ihr Nest.")
                    .font(LumiFont.nunito(20, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
                    .multilineTextAlignment(.center)

                Spacer()

                GlowingGlassButton(title: "Zurück", systemImage: "chevron.left", accessibilityHint: "Einen Schritt zurück") {
                    coordinator.goBack()
                }
            }
            .padding(.horizontal, LumiMetrics.screenPadding)
            .padding(.bottom, 16)
        }
    }
}

#Preview {
    UpcomingModuleView(route: .offlineStories)
        .environment(AppCoordinator())
        .preferredColorScheme(.dark)
}
