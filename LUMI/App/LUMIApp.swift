import SwiftUI

@main
struct LUMIApp: App {
    @State private var coordinator = AppCoordinator()
    @State private var videoEngine = LumiVideoEngine()

    init() {
        AudioSessionManager.configureForAmbientPlayback()
        LumiFont.verifyRegisteredFonts()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(coordinator)
                .environment(videoEngine)
                .preferredColorScheme(.dark)
        }
    }
}

/// Wurzel der Navigation. Die App bleibt dauerhaft in Lumis Nachtwelt.
struct RootView: View {
    @Environment(AppCoordinator.self) private var coordinator

    var body: some View {
        @Bindable var coordinator = coordinator

        NavigationStack(path: $coordinator.path) {
            IntroView()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: AppCoordinator.Route.self) { route in
                    UpcomingModuleView(route: route)
                        .toolbar(.hidden, for: .navigationBar)
                }
        }
        .tint(LumiColor.lumiGold)
    }
}
