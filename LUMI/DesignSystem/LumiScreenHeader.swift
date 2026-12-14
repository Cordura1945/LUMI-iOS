import SwiftUI

/// Kopfzeile der Unter-Screens: runder Zurück-Knopf (60 pt) und zentrierte Überschrift.
struct LumiScreenHeader: View {
    let title: String
    let subtitle: String?
    let backTitle: String
    let onBack: () -> Void

    init(title: String, subtitle: String? = nil, backTitle: String = "Zurück", onBack: @escaping () -> Void) {
        self.title = title
        self.subtitle = subtitle
        self.backTitle = backTitle
        self.onBack = onBack
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(LumiColor.lumiGold)
                        .frame(width: LumiMetrics.minTouchTarget, height: LumiMetrics.minTouchTarget)
                }
                .buttonStyle(GlowingGlassButtonStyle(cornerRadius: LumiMetrics.minTouchTarget / 2))
                .accessibilityLabel(backTitle)

                Spacer()
            }

            Text(title)
                .font(LumiFont.fraunces(32, relativeTo: .largeTitle))
                .foregroundStyle(LumiColor.textWarmWhite)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            if let subtitle {
                Text(subtitle)
                    .font(LumiFont.nunito(17, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.top, 8)
    }
}

/// Ruhige Karte für den Elternbereich (`nightSkySurface` mit feinem Goldrand).
struct LumiPanel<Content: View>: View {
    let title: String
    let systemImage: String
    let content: Content

    init(title: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        VStack(alignment: .leading, spacing: 16) {
            Label {
                Text(title)
                    .font(LumiFont.fraunces(22, relativeTo: .title2))
                    .foregroundStyle(LumiColor.textWarmWhite)
            } icon: {
                Image(systemName: systemImage)
                    .foregroundStyle(LumiColor.lumiGold)
            }
            .accessibilityAddTraits(.isHeader)

            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(LumiColor.nightSkySurface.opacity(0.88)))
        .overlay(shape.strokeBorder(LumiColor.lumiGold.opacity(0.22), lineWidth: 1))
    }
}

/// Auswahl-Chip (Alter, Lieblingsthemen). Ausgewählt: goldener Verlaufsrand.
struct LumiChipStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        configuration.label
            .font(LumiFont.nunito(17, weight: .bold))
            .foregroundStyle(isSelected ? LumiColor.textWarmWhite : LumiColor.textMutedStar)
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .background(shape.fill(isSelected ? LumiColor.lumiGold.opacity(0.2) : Color.white.opacity(0.06)))
            .overlay {
                if isSelected {
                    shape.strokeBorder(LumiColor.glowBorder, lineWidth: 2)
                } else {
                    shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                }
            }
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// Glas-Knopf mit Korallen-Rand für unwiderrufliche Aktionen (z. B. „Alle Daten löschen“).
struct LumiDestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: LumiMetrics.buttonCornerRadius, style: .continuous)

        configuration.label
            .font(LumiFont.nunito(19, weight: .heavy))
            .foregroundStyle(LumiColor.alertCoral)
            .frame(maxWidth: .infinity, minHeight: LumiMetrics.minTouchTarget)
            .background(shape.fill(LumiColor.alertCoral.opacity(configuration.isPressed ? 0.2 : 0.1)))
            .overlay(shape.strokeBorder(LumiColor.alertCoral.opacity(0.8), lineWidth: 1.5))
            .contentShape(shape)
    }
}

/// Rundes Profil-Symbol mit warmem Laternenlicht.
struct ChildAvatarBadge: View {
    let avatar: ChildAvatar
    let size: CGFloat
    let isHighlighted: Bool

    init(avatar: ChildAvatar, size: CGFloat = 64, isHighlighted: Bool = false) {
        self.avatar = avatar
        self.size = size
        self.isHighlighted = isHighlighted
    }

    var body: some View {
        Image(systemName: avatar.systemImage)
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
            .overlay {
                if isHighlighted {
                    Circle().strokeBorder(LumiColor.glowBorder, lineWidth: 3)
                } else {
                    Circle().strokeBorder(LumiColor.lumiGold.opacity(0.3), lineWidth: 1.5)
                }
            }
            .accessibilityHidden(true)
    }
}

#Preview {
    ZStack {
        NightSkyBackground().ignoresSafeArea()
        VStack(spacing: 20) {
            LumiScreenHeader(title: "Wer hört heute zu?") {}
            HStack {
                ChildAvatarBadge(avatar: .hare)
                ChildAvatarBadge(avatar: .fish, isHighlighted: true)
            }
            LumiPanel(title: "Beispiel", systemImage: "star.fill") {
                Button("Ausgewählt") {}.buttonStyle(LumiChipStyle(isSelected: true))
            }
        }
        .padding(LumiMetrics.screenPadding)
    }
    .preferredColorScheme(.dark)
}
