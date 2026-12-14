import SwiftUI

/// Leuchtender Glas-Knopf über dem Nachthimmel.
/// Kombiniert immer ein klares Icon mit einem kurzen Wort, da 2- bis 5-Jährige noch nicht lesen können.
struct GlowingGlassButton: View {
    enum Size {
        /// Zentrale Aktion (72 pt hoch)
        case primary
        /// Nebenaktion, z. B. „Eltern“ (60 pt hoch, nie kleiner)
        case secondary

        var height: CGFloat {
            switch self {
            case .primary: LumiMetrics.primaryTouchTarget
            case .secondary: LumiMetrics.minTouchTarget
            }
        }

        var iconSize: CGFloat {
            switch self {
            case .primary: 28
            case .secondary: 22
            }
        }

        var textSize: CGFloat {
            switch self {
            case .primary: 24
            case .secondary: 19
            }
        }
    }

    let title: String
    let systemImage: String
    let size: Size
    let accessibilityHint: String
    let action: () -> Void

    @State private var tapCount = 0

    init(
        title: String,
        systemImage: String,
        size: Size = .primary,
        accessibilityHint: String = "",
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.size = size
        self.accessibilityHint = accessibilityHint
        self.action = action
    }

    var body: some View {
        Button {
            tapCount += 1
            action()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.system(size: size.iconSize, weight: .bold))
                    .foregroundStyle(LumiColor.lumiGold)
                    .frame(width: size.iconSize + 8)
                Text(title)
                    .font(LumiFont.nunito(size.textSize, weight: .heavy, relativeTo: .title3))
                    .foregroundStyle(LumiColor.textWarmWhite)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, minHeight: size.height)
        }
        .buttonStyle(GlowingGlassButtonStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
        .accessibilityLabel(title)
        .accessibilityHint(accessibilityHint)
    }
}

/// Glas-Optik nach Spec: transluzente Fläche, 1,5-pt-Rand Gold → Amber, sanfter Lichtschein (0,25 Deckkraft).
struct GlowingGlassButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = LumiMetrics.buttonCornerRadius

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let pressed = configuration.isPressed

        configuration.label
            .background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay(shape.fill(Color.white.opacity(pressed ? 0.14 : 0.08)))
            }
            .overlay {
                shape.strokeBorder(LumiColor.glowBorder, lineWidth: 1.5)
            }
            .shadow(color: LumiColor.lumiGold.opacity(pressed ? 0.4 : 0.25), radius: pressed ? 20 : 14)
            .shadow(color: LumiColor.lumiAmber.opacity(0.25), radius: 6, y: 3)
            .contentShape(shape)
            .scaleEffect(pressed && !reduceMotion ? 0.96 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.7), value: pressed)
    }
}

#Preview {
    ZStack {
        LumiColor.nightSkyDeep.ignoresSafeArea()
        VStack(spacing: LumiMetrics.buttonSpacing) {
            GlowingGlassButton(title: "Sprechen", systemImage: "bubble.left.and.bubble.right.fill") {}
            GlowingGlassButton(title: "Geschichten", systemImage: "book.fill") {}
            GlowingGlassButton(title: "Eltern", systemImage: "lock.fill", size: .secondary) {}
        }
        .padding(LumiMetrics.screenPadding)
    }
    .preferredColorScheme(.dark)
}
