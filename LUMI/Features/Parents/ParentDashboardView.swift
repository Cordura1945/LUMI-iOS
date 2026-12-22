import OSLog
import SwiftData
import SwiftUI

/// Elternbereich (erste Ausbaustufe): Kinderprofile, Lumis Einstellungen, Datenschutz.
struct ParentDashboardView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ChildProfile.createdAt) private var profiles: [ChildProfile]
    @Query(sort: \ParentSettings.updatedAt) private var settingsList: [ParentSettings]

    @State private var isConfirmingDeleteAll = false
    /// Kind, das gerade mit Lumi spricht (`nil` = automatisch: letztes Gespräch bzw. erstes Profil)
    @State private var preferredChildID: UUID?
    @State private var statusMessage: String?

    private static let logger = Logger(subsystem: "de.lumi.app", category: "ParentDashboard")

    private var store: LocalMemoryStore {
        LocalMemoryStore(context: modelContext)
    }

    var body: some View {
        ZStack {
            NightSkyBackground()
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    LumiScreenHeader(
                        title: "Elternbereich",
                        subtitle: "Profile und Einstellungen bleiben auf diesem Gerät.",
                        backTitle: "Elternbereich verlassen"
                    ) {
                        coordinator.leaveParentArea()
                    }

                    TalkModePanel()

                    profilesPanel

                    ConversationInsightsPanel(
                        profiles: profiles,
                        dailyLimitMinutes: settingsList.first?.dailyLimitMinutes ?? ParentSettingsLimits.defaultDailyLimitMinutes
                    )

                    if let settings = settingsList.first {
                        ParentSettingsPanel(settings: settings) {
                            saveSettings(settings)
                        }
                    }

                    privacyPanel

                    if let statusMessage {
                        Text(statusMessage)
                            .font(LumiFont.nunito(17, weight: .semibold))
                            .foregroundStyle(LumiColor.textMutedStar)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, LumiMetrics.screenPadding)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .task {
            ensureSettings()
            preferredChildID = ActiveChildResolver(store: store).preferredChildID
        }
        .confirmationDialog("Alle Daten löschen?", isPresented: $isConfirmingDeleteAll, titleVisibility: .visible) {
            Button("Alle Daten löschen", role: .destructive) {
                deleteAllData()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Alle Kinderprofile, Gespräche, Hinweise und Einstellungen werden sofort und unwiderruflich von diesem Gerät gelöscht.")
        }
    }

    // MARK: - Bereiche

    private var profilesPanel: some View {
        LumiPanel(title: "Kinderprofile", systemImage: "person.2.fill") {
            if profiles.isEmpty {
                Text("Noch kein Kind im Nest.")
                    .font(LumiFont.nunito(17, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
            }

            ForEach(profiles) { profile in
                Button {
                    coordinator.open(.profileEditor(profileID: profile.id))
                } label: {
                    ProfileRow(profile: profile)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Profil bearbeiten")
            }

            if profiles.count > 1 {
                activeChildPicker
            }

            let isFull = profiles.count >= LocalMemoryStore.maxProfiles
            GlowingGlassButton(
                title: "Kind hinzufügen",
                systemImage: "plus",
                size: .secondary,
                accessibilityHint: "Neues Kinderprofil anlegen"
            ) {
                coordinator.open(.profileEditor(profileID: nil))
            }
            .disabled(isFull)
            .opacity(isFull ? 0.45 : 1)

            if isFull {
                Text(ProfileValidationError.profileLimitReached.message)
                    .font(LumiFont.nunito(15, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
            }
        }
    }

    /// Kinder wählen nichts aus: Hier legen Eltern fest, wer gerade mit Lumi spricht.
    private var activeChildPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Wer spricht gerade mit Lumi?")
                .font(LumiFont.nunito(17, weight: .heavy))
                .foregroundStyle(LumiColor.textWarmWhite)

            Picker("Wer spricht gerade mit Lumi?", selection: preferredChildBinding) {
                Text("Automatisch (zuletzt gesprochen)").tag(UUID?.none)
                ForEach(profiles) { profile in
                    Text(profile.name).tag(UUID?.some(profile.id))
                }
            }
            .pickerStyle(.menu)
            .tint(LumiColor.lumiGold)
            .frame(minHeight: LumiMetrics.minTouchTarget)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var preferredChildBinding: Binding<UUID?> {
        Binding(
            get: {
                guard let preferredChildID, profiles.contains(where: { $0.id == preferredChildID }) else { return nil }
                return preferredChildID
            },
            set: { newValue in
                preferredChildID = newValue
                ActiveChildResolver(store: store).setPreferredChildID(newValue)
            }
        )
    }

    private var privacyPanel: some View {
        LumiPanel(title: "Datenschutz", systemImage: "lock.shield.fill") {
            Text("Lumi speichert Vorname, Alter, Lieblingsthemen, gemerkte Fakten und den Gesprächsverlauf nur geschützt auf diesem Gerät. In den Offline-Modi verlässt nichts das Gerät, auch keine Stimme. Nur im Online-Modus gehen die Stimme sowie Alter und Lieblingsthemen an den Dienst, nie der gespeicherte Name. Es gibt keinen Cloud-Sync und kein iCloud-Backup dieser Daten.")
                .font(LumiFont.nunito(16, weight: .semibold))
                .foregroundStyle(LumiColor.textMutedStar)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                isConfirmingDeleteAll = true
            } label: {
                Label("Alle Daten löschen", systemImage: "trash.fill")
            }
            .buttonStyle(LumiDestructiveButtonStyle())
        }
    }

    // MARK: - Aktionen

    private func ensureSettings() {
        do {
            try store.settings()
        } catch {
            Self.logger.error("Einstellungen konnten nicht geladen werden: \(error.localizedDescription, privacy: .public)")
            statusMessage = "Die Einstellungen konnten nicht geladen werden."
        }
    }

    private func saveSettings(_ settings: ParentSettings) {
        do {
            try store.saveSettings(settings)
        } catch {
            Self.logger.error("Einstellungen konnten nicht gespeichert werden: \(error.localizedDescription, privacy: .public)")
            statusMessage = "Die Einstellungen konnten nicht gespeichert werden."
        }
    }

    private func deleteAllData() {
        do {
            try store.deleteAllData()
            ActiveChildResolver(store: store).setPreferredChildID(nil)
            preferredChildID = nil
            statusMessage = "Alle Daten wurden gelöscht."
        } catch {
            Self.logger.error("Löschen fehlgeschlagen: \(error.localizedDescription, privacy: .public)")
            statusMessage = "Löschen hat nicht geklappt. Bitte noch einmal versuchen."
        }
    }
}

/// Zeile eines Kinderprofils im Elternbereich.
private struct ProfileRow: View {
    let profile: ChildProfile

    var body: some View {
        HStack(spacing: 14) {
            ChildAvatarBadge(avatar: profile.avatar, size: 48)

            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name)
                    .font(LumiFont.nunito(19, weight: .heavy))
                    .foregroundStyle(LumiColor.textWarmWhite)
                Text(detailText)
                    .font(LumiFont.nunito(15, weight: .semibold))
                    .foregroundStyle(LumiColor.textMutedStar)
                    .lineLimit(2)
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.right")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(LumiColor.lumiGold)
                .accessibilityHidden(true)
        }
        .frame(minHeight: LumiMetrics.minTouchTarget)
        .contentShape(Rectangle())
    }

    private var detailText: String {
        let topics = profile.favoriteTopics.map(\.title)
        let age = "\(profile.age) Jahre"
        return topics.isEmpty ? age : ([age] + topics).joined(separator: " · ")
    }
}

/// Lumis Einstellungen: Stimme, Sprechtempo, Zuhör-Geduld, Tageslimit.
struct ParentSettingsPanel: View {
    @Bindable var settings: ParentSettings
    let onChange: () -> Void

    private static let germanLocale = Locale(identifier: "de_DE")

    init(settings: ParentSettings, onChange: @escaping () -> Void) {
        self.settings = settings
        self.onChange = onChange
    }

    var body: some View {
        LumiPanel(title: "Lumis Einstellungen", systemImage: "slider.horizontal.3") {
            VStack(alignment: .leading, spacing: 22) {
                settingBlock(title: "Stimme", value: nil) {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Stimme", selection: $settings.voiceID) {
                            ForEach(LumiVoice.allCases) { voice in
                                Text(voice.title).tag(voice.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text(settings.voice.detail)
                            .font(LumiFont.nunito(15, weight: .semibold))
                            .foregroundStyle(LumiColor.textMutedStar)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                settingBlock(title: "Sprechtempo", value: speechRateText) {
                    Slider(
                        value: $settings.speechRate,
                        in: ParentSettingsLimits.speechRate,
                        step: ParentSettingsLimits.speechRateStep
                    ) {
                        Text("Sprechtempo")
                    } minimumValueLabel: {
                        Image(systemName: "tortoise.fill").foregroundStyle(LumiColor.textMutedStar)
                    } maximumValueLabel: {
                        Image(systemName: "hare.fill").foregroundStyle(LumiColor.textMutedStar)
                    }
                    .accessibilityValue(speechRateText)
                }

                settingBlock(title: "Zuhör-Geduld", value: patienceText) {
                    Slider(
                        value: $settings.listeningPatienceSeconds,
                        in: ParentSettingsLimits.listeningPatience,
                        step: ParentSettingsLimits.listeningPatienceStep
                    ) {
                        Text("Zuhör-Geduld")
                    }
                    .accessibilityValue(patienceText)

                    Text("So lange wartet Lumi, wenn Ihr Kind mitten im Satz nachdenkt.")
                        .font(LumiFont.nunito(14, weight: .semibold))
                        .foregroundStyle(LumiColor.textMutedStar)
                        .fixedSize(horizontal: false, vertical: true)
                }

                settingBlock(title: "Tageslimit", value: nil) {
                    Stepper(
                        value: $settings.dailyLimitMinutes,
                        in: ParentSettingsLimits.dailyLimitMinutes,
                        step: ParentSettingsLimits.dailyLimitStep
                    ) {
                        Text("\(settings.dailyLimitMinutes) Minuten pro Tag")
                            .font(LumiFont.nunito(17, weight: .bold))
                            .foregroundStyle(LumiColor.textWarmWhite)
                    }
                    .frame(minHeight: 44)
                }
            }
            .tint(LumiColor.lumiGold)
        }
        .onChange(of: settings.voiceID) { _, _ in onChange() }
        .onChange(of: settings.speechRate) { _, _ in onChange() }
        .onChange(of: settings.listeningPatienceSeconds) { _, _ in onChange() }
        .onChange(of: settings.dailyLimitMinutes) { _, _ in onChange() }
    }

    private var speechRateText: String {
        let percent = Int((settings.speechRate * 100).rounded())
        return "\(percent) %"
    }

    private var patienceText: String {
        let seconds = settings.listeningPatienceSeconds.formatted(
            .number.precision(.fractionLength(1)).locale(Self.germanLocale)
        )
        return "\(seconds) s"
    }

    private func settingBlock<Content: View>(
        title: String,
        value: String?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(LumiFont.nunito(17, weight: .heavy))
                    .foregroundStyle(LumiColor.textWarmWhite)
                Spacer()
                if let value {
                    Text(value)
                        .font(LumiFont.nunito(17, weight: .bold))
                        .foregroundStyle(LumiColor.lumiGold)
                        .monospacedDigit()
                }
            }
            content()
        }
    }
}

#Preview {
    ParentDashboardView()
        .environment(AppCoordinator())
        .modelContainer(LumiPersistence.makeInMemoryContainer())
        .preferredColorScheme(.dark)
}
