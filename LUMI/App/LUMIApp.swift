import SwiftData
import SwiftUI

@main
struct LUMIApp: App {
    @State private var coordinator: AppCoordinator
    @State private var videoEngine: LumiVideoEngine
    private let modelContainer: ModelContainer

    init() {
        AudioSessionManager.configureForAmbientPlayback()
        LumiFont.verifyRegisteredFonts()

        let container = LumiPersistence.makeContainer(inMemory: DebugLaunchOptions.usesInMemoryStore)
        DebugLaunchOptions.prepare(container.mainContext)
        modelContainer = container
        let startCoordinator = AppCoordinator(path: DebugLaunchOptions.startPath)
        startCoordinator.opening = DebugLaunchOptions.playsOpening ? LumiStartGreeting.makeOpening(store: LocalMemoryStore(context: container.mainContext)) : nil
        let startsAwake = DebugLaunchOptions.skipsSleepScreen || startCoordinator.opening != nil
        startCoordinator.isLumiAwake = startsAwake
        _coordinator = State(initialValue: startCoordinator)

        // Lumi als 3D-Figur (`Lumi.html`, Lumi V8). Rückfall: Rive-Figur, sonst Video.
        let engine = LumiVideoEngine()
        let figure = Lumi3DFigure(startsAsleep: !startsAwake)
        engine.attach(figure: figure)
        // Schon beim Start laden, nicht erst wenn der Schlafbildschirm erscheint
        figure.prepare()
        _videoEngine = State(initialValue: engine)

        // Bei jedem Wechsel der Gesprächsart: laufende Antworten abbrechen und das alte Modell aus dem Speicher nehmen.
        TalkModeStore.shared.onChange = { LocalModelRuntime.shared.unload() }
        if let mode = DebugLaunchOptions.talkMode {
            TalkModeStore.shared.select(mode)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(coordinator)
                .environment(videoEngine)
                .preferredColorScheme(.dark)
        }
        .modelContainer(modelContainer)
    }
}

/// Wurzel der Navigation: Lumi im Vollbild, darüber nur der Elternbereich.
struct RootView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.scenePhase) private var scenePhase
    /// Der Startbildschirm geht weich ins Baumhaus über, statt hart umzuspringen.
    @State private var coversStart = true

    var body: some View {
        @Bindable var coordinator = coordinator

        NavigationStack(path: $coordinator.path) {
            IntroView()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: AppCoordinator.Route.self) { route in
                    destination(for: route)
                        .toolbar(.hidden, for: .navigationBar)
                }
        }
        .tint(LumiColor.lumiGold)
        .background(Color("StartNacht").ignoresSafeArea())
        .overlay {
            Color("StartNacht")
                .ignoresSafeArea()
                .opacity(coversStart ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .task {
            // Einen Moment warten, bis das große Bild vom Baumhaus gezeichnet ist
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.easeOut(duration: 0.7)) { coversStart = false }
        }
        .onChange(of: scenePhase) { _, newPhase in
            // Elternbereich schließt sich, sobald die App in den Hintergrund geht.
            if newPhase == .background {
                coordinator.leaveParentArea()
                // Im Hintergrund darf nicht gerechnet werden, und iOS braucht den Speicher.
                LocalModelRuntime.shared.unload()
            }
        }
    }

    @ViewBuilder
    private func destination(for route: AppCoordinator.Route) -> some View {
        switch route {
        case .parentalGate:
            ParentalGateView()
        case .parentDashboard:
            ParentDashboardView()
        case .profileEditor(let profileID):
            ProfileEditorView(profileID: profileID)
        }
    }
}
