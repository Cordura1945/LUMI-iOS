import SwiftData
import SwiftUI

/// Das Nest: „Wer hört heute zu?“ – große Profil-Kacheln und der Eltern-Knopf.
struct NestProfileView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Query(sort: \ChildProfile.createdAt) private var profiles: [ChildProfile]

    private let columns = [
        GridItem(.flexible(), spacing: LumiMetrics.buttonSpacing),
        GridItem(.flexible(), spacing: LumiMetrics.buttonSpacing)
    ]

    var body: some View {
        ZStack {
            NightSkyBackground()
                .ignoresSafeArea()

            VStack(spacing: 20) {
                LumiScreenHeader(title: "Wer hört heute zu?", backTitle: "Zurück zu Lumi") {
                    coordinator.goBack()
                }

                if profiles.isEmpty {
                    Spacer(minLength: 0)
                    EmptyNestView()
                    Spacer(minLength: 0)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: LumiMetrics.buttonSpacing) {
                            ForEach(profiles) { profile in
                                ChildProfileTile(profile: profile) {
                                    coordinator.startConversation(with: profile.id)
                                }
                            }
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal, 4)
                    }
                    .scrollIndicators(.hidden)
                }

                GlowingGlassButton(
                    title: "Eltern",
                    systemImage: "lock.fill",
                    size: .secondary,
                    accessibilityHint: "Kinder hinzufügen und Einstellungen. Nur für Erwachsene."
                ) {
                    coordinator.open(.parentalGate)
                }
                .padding(.horizontal, 56)
            }
            .padding(.horizontal, LumiMetrics.screenPadding)
            .padding(.bottom, 16)
        }
    }
}

/// Große Kachel pro Kind: Bild-Symbol und Name (mind. 156 pt hoch).
struct ChildProfileTile: View {
    let profile: ChildProfile
    let action: () -> Void

    @State private var tapCount = 0

    init(profile: ChildProfile, action: @escaping () -> Void) {
        self.profile = profile
        self.action = action
    }

    var body: some View {
        Button {
            tapCount += 1
            action()
        } label: {
            VStack(spacing: 12) {
                ChildAvatarBadge(avatar: profile.avatar, size: 72)
                Text(profile.name)
                    .font(LumiFont.nunito(24, weight: .heavy, relativeTo: .title3))
                    .foregroundStyle(LumiColor.textWarmWhite)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 156)
        }
        .buttonStyle(GlowingGlassButtonStyle())
        .sensoryFeedback(.impact(weight: .light), trigger: tapCount)
        .accessibilityLabel("\(profile.name), \(profile.age) Jahre")
        .accessibilityHint("Mit Lumi sprechen")
    }
}

/// Hinweis, solange noch kein Kind angelegt ist.
struct EmptyNestView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "moon.stars.fill")
                .font(.system(size: 56, weight: .bold))
                .foregroundStyle(LumiColor.lumiGold)
                .shadow(color: LumiColor.lumiAmber.opacity(0.4), radius: 16)
                .accessibilityHidden(true)

            Text("Das Nest ist noch leer.")
                .font(LumiFont.fraunces(26, relativeTo: .title2))
                .foregroundStyle(LumiColor.textWarmWhite)
                .multilineTextAlignment(.center)

            Text("Mama oder Papa legen über „Eltern“ zuerst ein Profil an.")
                .font(LumiFont.nunito(19, weight: .semibold))
                .foregroundStyle(LumiColor.textMutedStar)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NestProfileView()
        .environment(AppCoordinator())
        .modelContainer(LumiPersistence.makeInMemoryContainer())
        .preferredColorScheme(.dark)
}
