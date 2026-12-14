import SwiftUI

/// Eltern-Sperre: wechselnde Rechenaufgabe mit großen Zifferntasten.
struct ParentalGateView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @State private var model = ParentalGateModel()
    @State private var tapCount = 0

    private enum Key: Hashable, Identifiable {
        case digit(Int)
        case delete
        case submit

        var id: Self { self }
    }

    private let keys: [Key] = (1...9).map { Key.digit($0) } + [.delete, .digit(0), .submit]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: 3)

    var body: some View {
        ZStack {
            NightSkyBackground()
                .ignoresSafeArea()

            VStack(spacing: 20) {
                LumiScreenHeader(title: "Elternbereich", subtitle: "Nur für Erwachsene: Bitte löse diese Aufgabe.") {
                    coordinator.goBack()
                }

                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let isLocked = model.isLocked(at: context.date)

                    VStack(spacing: 20) {
                        if isLocked {
                            lockedView(seconds: model.remainingLockSeconds(at: context.date))
                        } else {
                            challengeView
                        }

                        keypad
                            .disabled(isLocked)
                            .opacity(isLocked ? 0.35 : 1)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, LumiMetrics.screenPadding)
            .padding(.bottom, 16)
        }
        .sensoryFeedback(.selection, trigger: tapCount)
    }

    private var challengeView: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Text("\(model.challenge.question) =")
                    .font(LumiFont.fraunces(40, relativeTo: .largeTitle))
                    .foregroundStyle(LumiColor.lumiGold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(model.input.isEmpty ? "?" : model.input)
                    .font(LumiFont.nunito(36, weight: .heavy, relativeTo: .largeTitle))
                    .foregroundStyle(model.input.isEmpty ? LumiColor.textMutedStar : LumiColor.textWarmWhite)
                    .frame(minWidth: 104, minHeight: 68)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(LumiColor.glowBorder, lineWidth: 1.5)
                    )
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.challenge.spokenQuestion)
            .accessibilityValue(model.input.isEmpty ? "Noch keine Eingabe" : model.input)

            Text(feedbackText)
                .font(LumiFont.nunito(17, weight: .semibold))
                .foregroundStyle(LumiColor.alertCoral)
                .multilineTextAlignment(.center)
                .frame(minHeight: 24)
                .opacity(feedbackText.isEmpty ? 0 : 1)
        }
    }

    private func lockedView(seconds: Int) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "hourglass")
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(LumiColor.lumiAmber)
                .accessibilityHidden(true)
            Text("Kurze Pause")
                .font(LumiFont.fraunces(28, relativeTo: .title1))
                .foregroundStyle(LumiColor.textWarmWhite)
            Text("Neuer Versuch in \(seconds) Sekunden.")
                .font(LumiFont.nunito(18, weight: .semibold))
                .foregroundStyle(LumiColor.textMutedStar)
        }
        .frame(minHeight: 106)
        .accessibilityElement(children: .combine)
    }

    private var feedbackText: String {
        switch model.feedback {
        case .none, .locked:
            return ""
        case .wrong(let remaining):
            return remaining == 1
                ? "Leider falsch. Neue Aufgabe, noch 1 Versuch."
                : "Leider falsch. Neue Aufgabe, noch \(remaining) Versuche."
        }
    }

    private var keypad: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            ForEach(keys) { key in
                Button {
                    handle(key)
                } label: {
                    keyLabel(for: key)
                        .frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(GlowingGlassButtonStyle(cornerRadius: 22))
                .accessibilityLabel(accessibilityLabel(for: key))
            }
        }
    }

    @ViewBuilder
    private func keyLabel(for key: Key) -> some View {
        switch key {
        case .digit(let digit):
            Text("\(digit)")
                .font(LumiFont.nunito(30, weight: .heavy, relativeTo: .title1))
                .foregroundStyle(LumiColor.textWarmWhite)
        case .delete:
            Image(systemName: "delete.left.fill")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(LumiColor.textMutedStar)
        case .submit:
            Image(systemName: "checkmark")
                .font(.system(size: 28, weight: .heavy))
                .foregroundStyle(LumiColor.lumiGold)
        }
    }

    private func accessibilityLabel(for key: Key) -> String {
        switch key {
        case .digit(let digit): "\(digit)"
        case .delete: "Löschen"
        case .submit: "Bestätigen"
        }
    }

    private func handle(_ key: Key) {
        tapCount += 1
        switch key {
        case .digit(let digit):
            model.append(digit: digit)
        case .delete:
            model.deleteLast()
        case .submit:
            if model.submit() == .solved {
                coordinator.unlockParentArea()
            }
        }
    }
}

#Preview {
    ParentalGateView()
        .environment(AppCoordinator())
        .preferredColorScheme(.dark)
}
