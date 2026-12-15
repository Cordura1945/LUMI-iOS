import SwiftUI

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

/// Das Schlafbild auf dem Start-Screen: Lumi atmet ruhig, beim Aufwachen beginnt
/// die Laterne in ihrem Bauch warm zu leuchten.
struct SleepingLumiPainting: View {
    /// 0 = Laterne aus, 1 = Laterne leuchtet
    let lanternGlow: Double

    /// Mitte der Laterne im Bild (relativ zur Bildgröße 705 × 810 px)
    static let lanternCenter = UnitPoint(x: 0.53, y: 0.73)
    /// Seitenverhältnis des Bildes (Breite / Höhe)
    static let aspectRatio: CGFloat = 705.0 / 810.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBreathing = false

    var body: some View {
        Image("LumiSleeping")
            .resizable()
            .scaledToFit()
            .overlay {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    ZStack {
                        // Das Papier der Laterne selbst wird hell und warm (Struktur bleibt sichtbar).
                        Image("LumiSleeping")
                            .resizable()
                            .scaledToFit()
                            .colorMultiply(Color(hex: 0xFFE2A0))
                            .brightness(0.28)
                            .mask {
                                RadialGradient(
                                    gradient: Gradient(stops: [
                                        .init(color: .black, location: 0),
                                        .init(color: .black.opacity(0.85), location: 0.55),
                                        .init(color: .clear, location: 1)
                                    ]),
                                    center: Self.lanternCenter,
                                    startRadius: 0,
                                    endRadius: width * 0.24
                                )
                            }

                        // Weicher Lichtschein um die Laterne, atmet mit Lumi langsam mit.
                        RadialGradient(
                            gradient: Gradient(stops: [
                                .init(color: LumiColor.lumiGold.opacity(0.75), location: 0),
                                .init(color: LumiColor.lumiAmber.opacity(0.3), location: 0.5),
                                .init(color: .clear, location: 1)
                            ]),
                            center: Self.lanternCenter,
                            startRadius: 0,
                            endRadius: width * 0.38
                        )
                        .blendMode(.screen)
                        .scaleEffect(isBreathing && !reduceMotion ? 1.06 : 0.97)
                    }
                    .opacity(lanternGlow)
                }
                .allowsHitTesting(false)
            }
            .shadow(color: LumiColor.lumiAmber.opacity(0.45 * lanternGlow), radius: 40)
            .scaleEffect(isBreathing && !reduceMotion ? 1.015 : 1, anchor: .bottom)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 3.2).repeatForever(autoreverses: true),
                value: isBreathing
            )
            .accessibilityHidden(true)
            .onAppear {
                isBreathing = true
            }
    }
}

/// „Pssst … Lumi schläft.“ mit goldener Sternlinie, wie im Entwurf.
struct SleepCaption: View {
    var body: some View {
        VStack(spacing: 18) {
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
        }
        .accessibilityHidden(true)
    }
}

/// Feine Goldlinie mit Stern.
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
    ZStack {
        NightSkyBackground().ignoresSafeArea()
        VStack(spacing: 24) {
            SleepingLumiPainting(lanternGlow: 1)
                .frame(width: 320)
            SleepCaption()
        }
    }
    .preferredColorScheme(.dark)
}
