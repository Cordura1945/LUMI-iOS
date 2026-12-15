import AVFoundation
import SwiftData
import SwiftUI
import UIKit

/// Live-Gespräch mit Lumi: oben Lumi mit Laterne, darunter ihr Satz, Rätselkarte oder Antwort-Knöpfe,
/// Schnellwünsche und ein großer Auflegen-Knopf.
struct ConversationStageView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(LumiVideoEngine.self) private var videoEngine
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    @State private var model: ConversationModel?

    var body: some View {
        ZStack {
            NightSkyBackground()
                .ignoresSafeArea()

            if let model {
                ConversationContent(model: model, player: videoEngine.player) {
                    coordinator.goBack()
                }
            } else {
                ConversationConnectingView(player: videoEngine.player)
            }
        }
        .task {
            guard model == nil else { return }
            let newModel = ConversationModel(
                store: LocalMemoryStore(context: modelContext),
                video: videoEngine,
                mode: RealtimeMode.resolve()
            )
            model = newModel
            await newModel.start(childID: coordinator.activeChildID)
        }
        .onDisappear {
            model?.leave()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                model?.appWentToBackground()
            }
        }
    }
}

// MARK: - Inhalt je Phase

private struct ConversationContent: View {
    let model: ConversationModel
    let player: AVPlayer
    let onLeave: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        switch model.phase {
        case .preparing, .connecting:
            ConversationConnectingView(player: player)
        case .live, .closing:
            ConversationLiveView(model: model, player: player)
        case .ended(let reason):
            ConversationMessageView(
                systemImage: "sparkles",
                showsSleepingLumi: true,
                title: "Bis bald!",
                message: endMessage(for: reason)
            ) {
                GlowingGlassButton(title: "Zurück ins Nest", systemImage: "house.fill", accessibilityHint: "Zurück zur Profilauswahl", action: onLeave)
            }
        case .dailyLimitReached:
            ConversationMessageView(
                systemImage: "moon.stars.fill",
                showsSleepingLumi: true,
                title: "Lumi ist für heute müde",
                message: "Eure Gesprächszeit für heute ist schon aufgebraucht. Morgen erzählt Lumi dir gern weiter."
            ) {
                GlowingGlassButton(title: "Zurück ins Nest", systemImage: "house.fill", accessibilityHint: "Zurück zur Profilauswahl", action: onLeave)
            }
        case .microphoneDenied:
            ConversationMessageView(
                systemImage: "mic.slash.fill",
                title: "Lumi kann dich noch nicht hören",
                message: "Bitte frag Mama oder Papa, ob sie das Mikrofon für Lumi erlauben."
            ) {
                GlowingGlassButton(title: "Zurück ins Nest", systemImage: "house.fill", accessibilityHint: "Zurück zur Profilauswahl", action: onLeave)
                GlowingGlassButton(title: "Einstellungen", systemImage: "gearshape.fill", size: .secondary, accessibilityHint: "Öffnet die iPhone-Einstellungen für Eltern") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            }
        case .noChildSelected:
            ConversationMessageView(
                systemImage: "person.fill.questionmark",
                title: "Wer hört heute zu?",
                message: "Bitte wähle zuerst im Nest aus, wer mit Lumi sprechen möchte."
            ) {
                GlowingGlassButton(title: "Zurück ins Nest", systemImage: "house.fill", accessibilityHint: "Zurück zur Profilauswahl", action: onLeave)
            }
        case .failed(let message):
            ConversationMessageView(
                systemImage: "cloud.moon.fill",
                title: "Lumi ist gerade weit weg",
                message: message
            ) {
                GlowingGlassButton(title: "Nochmal versuchen", systemImage: "arrow.clockwise", accessibilityHint: "Lumi erneut rufen") {
                    Task { await model.retry() }
                }
                GlowingGlassButton(title: "Zurück ins Nest", systemImage: "house.fill", size: .secondary, accessibilityHint: "Zurück zur Profilauswahl", action: onLeave)
            }
        }
    }

    private func endMessage(for reason: ConversationEndReason) -> String {
        switch reason {
        case .goodnight, .timeLimit, .silence:
            "Lumi kuschelt sich jetzt an ihre Laterne und schläft ein. Schlaf auch du schön."
        case .hungUp, .interrupted:
            "Lumi freut sich schon auf das nächste Mal mit dir."
        case .connectionFailed:
            "Die Verbindung zu Lumi ist abgerissen. Versuch es gleich noch einmal."
        }
    }
}

// MARK: - Verbindungsaufbau

private struct ConversationConnectingView: View {
    let player: AVPlayer

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            LumiStageView(player: player)
                .frame(maxWidth: 260)
            ConversationStatusLabel(text: "Lumi wacht auf …", systemImage: "sparkles")
            ProgressView()
                .tint(LumiColor.lumiGold)
                .accessibilityHidden(true)
            Spacer()
        }
        .padding(.horizontal, LumiMetrics.screenPadding)
    }
}

// MARK: - Laufendes Gespräch

private struct ConversationLiveView: View {
    let model: ConversationModel
    let player: AVPlayer

    var body: some View {
        ZStack {
            VStack(spacing: 14) {
                storyTitleBar

                LumiStageView(player: player, cornerRadius: 36)
                    .frame(maxWidth: 230)

                ConversationStatusLabel(text: statusText, systemImage: statusImage)

                ScrollView {
                    VStack(spacing: 14) {
                        LumiSpeechBubble(text: model.lumiLine)

                        if let riddle = model.riddle {
                            RiddleCardView(riddle: riddle) { choice in
                                model.choose(choice)
                            }
                        } else if !model.quickChoices.isEmpty {
                            VStack(spacing: 12) {
                                ForEach(model.quickChoices, id: \.self) { choice in
                                    GlowingGlassButton(
                                        title: choice,
                                        systemImage: "bubble.left.fill",
                                        size: .secondary,
                                        accessibilityHint: "Antwort an Lumi"
                                    ) {
                                        model.choose(choice)
                                    }
                                }
                            }
                            .transition(.opacity)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)

                QuickWishBar(isEnabled: model.phase == .live) { wish in
                    model.quickWish(wish)
                }

                HangUpButton {
                    model.hangUp()
                }
            }
            .padding(.horizontal, LumiMetrics.screenPadding)
            .padding(.bottom, 12)
            .animation(.easeInOut(duration: 0.25), value: model.quickChoices)
            .animation(.easeInOut(duration: 0.25), value: model.riddle)

            if model.alertNotice != nil {
                ParentAlertOverlay {
                    model.acknowledgeAlert()
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: model.alertNotice)
    }

    @ViewBuilder
    private var storyTitleBar: some View {
        if let title = model.storyTitle {
            Label(title, systemImage: "book.closed.fill")
                .font(LumiFont.nunito(15, weight: .bold))
                .foregroundStyle(LumiColor.lumiGold)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(LumiColor.nightSkySurface.opacity(0.85)))
                .overlay(Capsule().strokeBorder(LumiColor.lumiGold.opacity(0.3), lineWidth: 1))
                .accessibilityLabel("Geschichte: \(title)")
        } else {
            Color.clear.frame(height: 8)
        }
    }

    private var statusText: String {
        if model.phase == .closing {
            return "Lumi sagt Gute Nacht …"
        }
        switch model.activity {
        case .listening: return "Lumi hört dir zu"
        case .lumiSpeaking: return "Lumi erzählt …"
        case .childSpeaking: return "Lumi hört dich!"
        }
    }

    private var statusImage: String {
        if model.phase == .closing {
            return "moon.zzz.fill"
        }
        switch model.activity {
        case .listening: return "ear.fill"
        case .lumiSpeaking: return "waveform"
        case .childSpeaking: return "mic.fill"
        }
    }
}

// MARK: - Bausteine

private struct ConversationStatusLabel: View {
    let text: String
    let systemImage: String

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(LumiFont.nunito(18, weight: .heavy))
            .foregroundStyle(LumiColor.textMutedStar)
            .contentTransition(.opacity)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

private struct LumiSpeechBubble: View {
    let text: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        Text(text.isEmpty ? "…" : text)
            .font(LumiFont.nunito(20, weight: .semibold))
            .foregroundStyle(LumiColor.paperInk)
            .multilineTextAlignment(.center)
            .lineSpacing(3)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(PaperBackground(shape: shape))
            .overlay(shape.strokeBorder(LumiColor.lumiGold.opacity(0.5), lineWidth: 1))
            .shadow(color: LumiColor.lumiAmber.opacity(0.18), radius: 12)
            .accessibilityLabel(text.isEmpty ? "Lumi sagt gleich etwas" : "Lumi sagt: \(text)")
    }
}

private struct RiddleCardView: View {
    let riddle: ConversationModel.Riddle
    let onChoose: (String) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

        VStack(spacing: 14) {
            VStack(spacing: 12) {
                Label("Rätsel", systemImage: "puzzlepiece.fill")
                    .font(LumiFont.nunito(16, weight: .heavy))
                    .foregroundStyle(LumiColor.paperAccent)

                Text(riddle.question)
                    .font(LumiFont.fraunces(22, relativeTo: .title2))
                    .foregroundStyle(LumiColor.paperInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if let hint = riddle.hint {
                    Label(hint, systemImage: "lightbulb.fill")
                        .font(LumiFont.nunito(16, weight: .bold))
                        .foregroundStyle(LumiColor.paperAccent)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(18)
            .background(PaperBackground(shape: shape))
            .overlay(shape.strokeBorder(LumiColor.glowBorder, lineWidth: 1.5))
            .shadow(color: LumiColor.lumiAmber.opacity(0.2), radius: 16)

            VStack(spacing: 12) {
                ForEach(riddle.choices, id: \.self) { choice in
                    GlowingGlassButton(
                        title: choice,
                        systemImage: "sparkle",
                        size: .secondary,
                        accessibilityHint: "Antwort auf das Rätsel"
                    ) {
                        onChoose(choice)
                    }
                }
            }
        }
    }
}

/// Warmes Papier (Textur aus dem Asset-Katalog) für Lumis Sprechblase und die Rätselkarte.
private struct PaperBackground<S: InsettableShape>: View {
    let shape: S

    var body: some View {
        Color.clear
            .overlay {
                Image("PaperTexture")
                    .resizable()
                    .scaledToFill()
            }
            .clipShape(shape)
            .accessibilityHidden(true)
    }
}

private struct QuickWishBar: View {
    let isEnabled: Bool
    let onWish: (QuickWish) -> Void

    var body: some View {
        HStack(spacing: 12) {
            ForEach(QuickWish.allCases) { wish in
                Button {
                    onWish(wish)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: wish.systemImage)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(LumiColor.lumiGold)
                        Text(wish.title)
                            .font(LumiFont.nunito(15, weight: .heavy))
                            .foregroundStyle(LumiColor.textWarmWhite)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, minHeight: LumiMetrics.primaryTouchTarget)
                }
                .buttonStyle(GlowingGlassButtonStyle(cornerRadius: 24))
                .accessibilityLabel(wish.title)
            }
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
    }
}

private struct HangUpButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Auflegen", systemImage: "phone.down.fill")
                .font(LumiFont.nunito(22, weight: .heavy))
                .foregroundStyle(LumiColor.textWarmWhite)
                .frame(maxWidth: .infinity, minHeight: LumiMetrics.primaryTouchTarget)
        }
        .buttonStyle(HangUpButtonStyle())
        .accessibilityHint("Beendet das Gespräch mit Lumi")
    }
}

/// Glas-Knopf mit warmem Korallen-Ton: deutlich als „Ende“ erkennbar, aber nicht erschreckend rot.
private struct HangUpButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: LumiMetrics.buttonCornerRadius, style: .continuous)

        configuration.label
            .background(shape.fill(LumiColor.alertCoral.opacity(configuration.isPressed ? 0.55 : 0.4)))
            .overlay(shape.strokeBorder(LumiColor.alertCoral, lineWidth: 1.5))
            .shadow(color: LumiColor.alertCoral.opacity(0.3), radius: 12)
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

/// Ruhiger, deutlicher Hinweis nach `alert_parents`.
private struct ParentAlertOverlay: View {
    let onAcknowledge: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 32, style: .continuous)

        ZStack {
            LumiColor.nightSkyDeep.opacity(0.82)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 52, weight: .bold))
                    .foregroundStyle(LumiColor.lumiAmber)
                    .shadow(color: LumiColor.lumiAmber.opacity(0.5), radius: 18)
                    .accessibilityHidden(true)

                Text("Bitte hol kurz Mama oder Papa ans Handy.")
                    .font(LumiFont.fraunces(28, relativeTo: .title1))
                    .foregroundStyle(LumiColor.textWarmWhite)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Lumi wartet hier auf dich.")
                    .font(LumiFont.nunito(19, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)

                GlowingGlassButton(
                    title: "Mama oder Papa ist da",
                    systemImage: "person.2.fill",
                    accessibilityHint: "Schließt den Hinweis"
                ) {
                    onAcknowledge()
                }
            }
            .padding(28)
            .background(shape.fill(LumiColor.nightSkySurface))
            .overlay(shape.strokeBorder(LumiColor.glowBorder, lineWidth: 2))
            .padding(.horizontal, LumiMetrics.screenPadding)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

/// Ruhiger Ganzseiten-Hinweis mit großen Knöpfen (Ende, Tageslimit, Fehler).
private struct ConversationMessageView<Buttons: View>: View {
    let systemImage: String
    let showsSleepingLumi: Bool
    let title: String
    let message: String
    let buttons: Buttons

    init(systemImage: String, showsSleepingLumi: Bool = false, title: String, message: String, @ViewBuilder buttons: () -> Buttons) {
        self.systemImage = systemImage
        self.showsSleepingLumi = showsSleepingLumi
        self.title = title
        self.message = message
        self.buttons = buttons()
    }

    var body: some View {
        VStack(spacing: 22) {
            Spacer()

            if showsSleepingLumi {
                SleepingLumiImage(maxWidth: 240)
            } else {
                Image(systemName: systemImage)
                    .font(.system(size: 56, weight: .bold))
                    .foregroundStyle(LumiColor.lumiGold)
                    .shadow(color: LumiColor.lumiAmber.opacity(0.4), radius: 16)
                    .accessibilityHidden(true)
            }

            Text(title)
                .font(LumiFont.fraunces(32, relativeTo: .largeTitle))
                .foregroundStyle(LumiColor.textWarmWhite)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text(message)
                .font(LumiFont.nunito(20, weight: .semibold))
                .foregroundStyle(LumiColor.textMutedStar)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()

            VStack(spacing: LumiMetrics.buttonSpacing) {
                buttons
            }
        }
        .padding(.horizontal, LumiMetrics.screenPadding)
        .padding(.bottom, 16)
    }
}
