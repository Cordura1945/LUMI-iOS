import SwiftUI

/// Start-Ritual: Lumi schläft an ihre Laterne gekuschelt. Eine sanfte Berührung weckt sie,
/// danach beginnt das Intro. Erscheint bei jedem App-Start.
struct SleepingLumiView: View {
    let onWake: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBreathing = false

    init(onWake: @escaping () -> Void) {
        self.onWake = onWake
    }

    var body: some View {
        ZStack {
            NightSkyBackground()
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Spacer(minLength: 12)

                SleepingLumiImage(maxWidth: 340)
                    .scaleEffect(isBreathing && !reduceMotion ? 1.015 : 1, anchor: .bottom)
                    .animation(
                        reduceMotion ? nil : .easeInOut(duration: 3.2).repeatForever(autoreverses: true),
                        value: isBreathing
                    )

                StarDivider()

                Text("Pssst … Lumi schläft.")
                    .font(LumiFont.fraunces(34, relativeTo: .largeTitle))
                    .italic()
                    .foregroundStyle(LumiColor.lumiGold)
                    .multilineTextAlignment(.center)

                Text("Weck sie mit einer sanften Berührung.")
                    .font(LumiFont.nunito(19, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
                    .multilineTextAlignment(.center)

                Spacer(minLength: 24)
            }
            .padding(.horizontal, LumiMetrics.screenPadding)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onWake)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pssst, Lumi schläft.")
        .accessibilityHint("Doppelt tippen, um Lumi zu wecken.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            onWake()
        }
        .onAppear {
            isBreathing = true
        }
    }
}

/// Die schlafende Eule mit weich auslaufendem Rand (passt auf jeden Nachthimmel).
struct SleepingLumiImage: View {
    var maxWidth: CGFloat = 340

    var body: some View {
        Image("LumiSleeping")
            .resizable()
            .scaledToFit()
            .frame(maxWidth: maxWidth)
            .accessibilityHidden(true)
    }
}

/// Feine Goldlinie mit Stern, wie im Entwurf.
private struct StarDivider: View {
    var body: some View {
        HStack(spacing: 12) {
            Capsule()
                .fill(LumiColor.lumiGold.opacity(0.6))
                .frame(width: 64, height: 1.5)
            Image(systemName: "sparkle")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(LumiColor.lumiGold)
            Capsule()
                .fill(LumiColor.lumiGold.opacity(0.6))
                .frame(width: 64, height: 1.5)
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    SleepingLumiView {}
        .preferredColorScheme(.dark)
}
