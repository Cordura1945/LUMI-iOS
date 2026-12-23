import OSLog
import SwiftData
import SwiftUI

/// Kind anlegen oder bearbeiten (nur hinter der Eltern-Sperre erreichbar).
struct ProfileEditorView: View {
    let profileID: UUID?

    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext

    @State private var draft = ChildProfileDraft()
    @State private var existingProfile: ChildProfile?
    @State private var hasLoaded = false
    @State private var showsValidation = false
    @State private var errorMessage: String?
    @State private var isConfirmingDelete = false
    @FocusState private var isNameFocused: Bool

    private static let logger = Logger(subsystem: "de.lumi.app", category: "ProfileEditor")
    private static let maxTypedNameLength = 30

    private let ageColumns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)
    private let topicColumns = [GridItem(.adaptive(minimum: 140), spacing: 10)]
    private let avatarColumns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    init(profileID: UUID?) {
        self.profileID = profileID
    }

    private var store: LocalMemoryStore {
        LocalMemoryStore(context: modelContext)
    }

    private var isEditing: Bool {
        profileID != nil
    }

    var body: some View {
        ZStack {
            NightSkyBackground()
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    LumiScreenHeader(
                        title: isEditing ? "Profil bearbeiten" : "Kind hinzufügen",
                        subtitle: "Nur Vor- oder Rufname. Lumi fragt nie nach Adresse oder Nachnamen.",
                        backTitle: "Abbrechen"
                    ) {
                        coordinator.goBack()
                    }

                    namePanel
                    agePanel
                    topicsPanel
                    avatarPanel

                    if let message = visibleErrorMessage {
                        Text(message)
                            .font(LumiFont.nunito(17, weight: .bold))
                            .foregroundStyle(LumiColor.alertCoral)
                            .multilineTextAlignment(.center)
                    }

                    GlowingGlassButton(
                        title: "Speichern",
                        systemImage: "checkmark",
                        accessibilityHint: "Profil speichern und zurück"
                    ) {
                        save()
                    }

                    if existingProfile != nil {
                        Button {
                            isConfirmingDelete = true
                        } label: {
                            Label("Profil löschen", systemImage: "trash.fill")
                        }
                        .buttonStyle(LumiDestructiveButtonStyle())
                    }
                }
                .padding(.horizontal, LumiMetrics.screenPadding)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .task {
            load()
        }
        .confirmationDialog(
            "Profil von \(existingProfile?.name ?? "") löschen?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible
        ) {
            Button("Profil löschen", role: .destructive) {
                deleteProfile()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Das Profil wird sofort und unwiderruflich von diesem Gerät gelöscht.")
        }
    }

    // MARK: - Bereiche

    private var namePanel: some View {
        LumiPanel(title: "Name", systemImage: "person.fill") {
            TextField("Vorname", text: $draft.name, prompt: Text("z. B. Mia").foregroundColor(LumiColor.textMutedStar))
                .font(LumiFont.nunito(22, weight: .bold))
                .foregroundStyle(LumiColor.textWarmWhite)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($isNameFocused)
                .padding(.horizontal, 16)
                .frame(minHeight: LumiMetrics.minTouchTarget)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(isNameFocused ? LumiColor.lumiGold : Color.white.opacity(0.16), lineWidth: 1.5)
                )
                .onChange(of: draft.name) { _, newValue in
                    if newValue.count > Self.maxTypedNameLength {
                        draft.name = String(newValue.prefix(Self.maxTypedNameLength))
                    }
                }

            if !draft.normalizedName.isEmpty {
                let isKnown = LumiNames.bundled.recorded(draft.normalizedName) != nil
                Label(
                    isKnown ? "Lumi kann diesen Namen sagen." : "Diesen Namen kann Lumi offline noch nicht sagen. Sie begrüßt dein Kind dann ohne Namen.",
                    systemImage: isKnown ? "checkmark.circle.fill" : "info.circle"
                )
                .font(LumiFont.nunito(15, weight: .semibold))
                .foregroundStyle(isKnown ? LumiColor.lumiGold : LumiColor.textMutedStar)
                .fixedSize(horizontal: false, vertical: true)
            }

            Text("\(draft.normalizedName.count) / \(ChildProfileDraft.maxNameLength) Zeichen")
                .font(LumiFont.nunito(14, weight: .semibold))
                .foregroundStyle(
                    draft.normalizedName.count > ChildProfileDraft.maxNameLength
                        ? LumiColor.alertCoral
                        : LumiColor.textMutedStar
                )
        }
    }

    private var agePanel: some View {
        LumiPanel(title: "Alter", systemImage: "birthday.cake.fill") {
            LazyVGrid(columns: ageColumns, spacing: 8) {
                ForEach(Array(ChildProfileDraft.ageRange), id: \.self) { age in
                    Button {
                        draft.age = age
                    } label: {
                        Text("\(age)")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LumiChipStyle(isSelected: draft.age == age))
                    .accessibilityLabel("\(age) Jahre")
                    .accessibilityAddTraits(draft.age == age ? .isSelected : [])
                }
            }
        }
    }

    private var topicsPanel: some View {
        LumiPanel(title: "Lieblingsthemen (bis zu \(ChildProfileDraft.maxTopics))", systemImage: "heart.fill") {
            LazyVGrid(columns: topicColumns, spacing: 10) {
                ForEach(ChildTopic.allCases) { topic in
                    let isSelected = draft.isSelected(topic)
                    let isAvailable = isSelected || draft.canAddMoreTopics

                    Button {
                        draft.toggle(topic)
                    } label: {
                        Label(topic.title, systemImage: topic.systemImage)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LumiChipStyle(isSelected: isSelected))
                    .disabled(!isAvailable)
                    .opacity(isAvailable ? 1 : 0.4)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private var avatarPanel: some View {
        LumiPanel(title: "Bild im Nest", systemImage: "sparkles") {
            LazyVGrid(columns: avatarColumns, spacing: 12) {
                ForEach(ChildAvatar.allCases) { avatar in
                    Button {
                        draft.avatar = avatar
                    } label: {
                        ChildAvatarBadge(avatar: avatar, size: 64, isHighlighted: draft.avatar == avatar)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(avatar.title)
                    .accessibilityAddTraits(draft.avatar == avatar ? .isSelected : [])
                }
            }
        }
    }

    private var visibleErrorMessage: String? {
        if let errorMessage {
            return errorMessage
        }
        guard showsValidation else { return nil }
        return draft.validationErrors.first?.message
    }

    // MARK: - Aktionen

    private func load() {
        guard !hasLoaded else { return }
        hasLoaded = true
        guard let profileID else { return }
        do {
            if let profile = try store.profile(id: profileID) {
                existingProfile = profile
                draft = ChildProfileDraft(profile: profile)
            } else {
                errorMessage = "Dieses Profil gibt es nicht mehr."
            }
        } catch {
            Self.logger.error("Profil konnte nicht geladen werden: \(error.localizedDescription, privacy: .public)")
            errorMessage = "Das Profil konnte nicht geladen werden."
        }
    }

    private func save() {
        errorMessage = nil
        showsValidation = true
        isNameFocused = false
        guard draft.isValid else { return }
        do {
            if let existingProfile {
                try store.update(existingProfile, from: draft)
            } else {
                try store.addProfile(from: draft)
            }
            coordinator.goBack()
        } catch let validationError as ProfileValidationError {
            errorMessage = validationError.message
        } catch {
            Self.logger.error("Profil konnte nicht gespeichert werden: \(error.localizedDescription, privacy: .public)")
            errorMessage = "Speichern hat nicht geklappt. Bitte noch einmal versuchen."
        }
    }

    private func deleteProfile() {
        guard let existingProfile else { return }
        let deletedID = existingProfile.id
        do {
            try store.delete(existingProfile)
            let resolver = ActiveChildResolver(store: store)
            if resolver.preferredChildID == deletedID {
                resolver.setPreferredChildID(nil)
            }
            coordinator.goBack()
        } catch {
            Self.logger.error("Profil konnte nicht gelöscht werden: \(error.localizedDescription, privacy: .public)")
            errorMessage = "Löschen hat nicht geklappt. Bitte noch einmal versuchen."
        }
    }
}

#Preview {
    ProfileEditorView(profileID: nil)
        .environment(AppCoordinator())
        .modelContainer(LumiPersistence.makeInMemoryContainer())
        .preferredColorScheme(.dark)
}
