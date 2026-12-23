import Speech
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Umschalter für den Offline-/Online-Vergleich, Modellverwaltung und Testlauf. Liegt hinter der Eltern-Sperre.
/// Beim Öffnen des Elternbereichs ist jedes Gespräch schon beendet, ein Wechsel trifft also nie eine laufende Sitzung.
struct TalkModePanel: View {
    @State private var store = TalkModeStore.shared
    @State private var library = LocalModelLibrary.shared
    @State private var trial = OfflineTrial()
    @State private var log = ComparisonLog.shared

    @State private var isConfirmingOnline = false
    @State private var isPickingFile = false
    @State private var downloadCandidate: LocalModelID?
    @State private var didCopy = false
    @State private var voiceName: String?

    private var isOnlineConfigured: Bool { TokenServiceConfiguration.fromBundle() != nil }

    var body: some View {
        LumiPanel(title: "Gesprächsart", systemImage: "arrow.left.arrow.right") {
            TalkModeBadge(text: "Aktiv: \(activeTitle)", isOnline: store.mode == .online)

            ForEach(TalkMode.allCases) { mode in
                modeRow(mode)
            }

            if store.mode == .localModel {
                modelSection
            }
            if store.mode.isOffline {
                readinessSection
            }
            trialSection
            measurementSection
        }
        .task { voiceName = LocalLumiSession.germanVoice()?.name ?? "keine deutsche Stimme gefunden" }
        .onDisappear { trial.cancel() }
        .confirmationDialog("Online-Modus einschalten?", isPresented: $isConfirmingOnline, titleVisibility: .visible) {
            Button("Einschalten, nur Erwachsene sprechen") { store.select(.online) }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Die Stimme wird über das Internet an ElevenLabs übertragen. Bitte nur mit Erwachsenen und erfundenen Dialogen testen. Nach einem Neustart der App ist wieder ein Offline-Modus aktiv.")
        }
        .confirmationDialog(
            "Modell herunterladen?",
            isPresented: Binding(get: { downloadCandidate != nil }, set: { if !$0 { downloadCandidate = nil } }),
            titleVisibility: .visible,
            presenting: downloadCandidate
        ) { id in
            Button("\(id.spec.sizeText) laden") { library.download(id) }
            Button("Abbrechen", role: .cancel) {}
        } message: { id in
            Text("\(id.spec.title) von huggingface.co, nur über WLAN. Die App muss dabei offen bleiben. \(id.spec.license)")
        }
        .fileImporter(isPresented: $isPickingFile, allowedContentTypes: [UTType(filenameExtension: "gguf") ?? .data, .data]) { result in
            guard case .success(let url) = result else { return }
            Task { await library.importFile(url) }
        }
    }

    private var activeTitle: String {
        store.mode == .localModel ? "Experiment, \(store.modelID.spec.title)" : store.mode.title
    }

    // MARK: - Modus

    private func modeRow(_ mode: TalkMode) -> some View {
        let isDisabled = mode == .online && !isOnlineConfigured
        return Button {
            guard mode != store.mode else { return }
            trial.cancel()
            if mode == .online {
                isConfirmingOnline = true
            } else {
                store.select(mode)
            }
        } label: {
            selectionRow(
                title: mode.title,
                detail: isDisabled ? "In diesem Build ist kein Token-Server eingetragen." : mode.detail,
                systemImage: mode.systemImage,
                isSelected: store.mode == mode
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.5 : 1)
        .accessibilityAddTraits(store.mode == mode ? .isSelected : [])
    }

    private func selectionRow(title: String, detail: String, systemImage: String, isSelected: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(LumiColor.lumiGold)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(LumiFont.nunito(18, weight: .heavy))
                    .foregroundStyle(LumiColor.textWarmWhite)
                note(detail)
            }
            Spacer(minLength: 4)
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(isSelected ? LumiColor.lumiGold : LumiColor.textMutedStar)
        }
        .frame(minHeight: LumiMetrics.minTouchTarget)
        .contentShape(Rectangle())
    }

    // MARK: - Modelle

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            heading("Modell")
            ForEach(LocalModelID.allCases) { id in
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        trial.cancel()
                        store.select(model: id)
                    } label: {
                        selectionRow(
                            title: id.spec.title,
                            detail: "\(id.spec.verdict) \(id.spec.sizeText)",
                            systemImage: "shippingbox.fill",
                            isSelected: store.modelID == id
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(store.modelID == id ? .isSelected : [])

                    if store.modelID == id {
                        modelActions(id)
                    }
                }
            }
            Toggle(isOn: $store.usesVerbatimKnowledge) {
                note("Geprüftes Wissen wörtlich sagen. Vor einem Test mit Kindern einschalten, denn kleine Modelle erklären manches falsch.")
            }
            .tint(LumiColor.lumiGold)
        }
    }

    @ViewBuilder
    private func modelActions(_ id: LocalModelID) -> some View {
        switch library.state(id) {
        case .missing:
            loadButtons(id)
        case .failed(let error):
            warning(error.message)
            loadButtons(id)
        case .downloading(let fraction):
            ProgressView(value: fraction)
                .tint(LumiColor.lumiGold)
            HStack {
                note("\(Int(fraction * 100)) % geladen. App bitte offen lassen.")
                Spacer()
                smallButton("Abbrechen", systemImage: "xmark") { library.cancelDownload(id) }
            }
        case .verifying:
            HStack(spacing: 10) {
                ProgressView()
                note("Prüfsumme wird geprüft …")
            }
        case .ready:
            HStack {
                Label("Bereit, Prüfsumme bestätigt", systemImage: "checkmark.seal.fill")
                    .font(LumiFont.nunito(15, weight: .bold))
                    .foregroundStyle(LumiColor.lumiGold)
                Spacer()
                smallButton("Löschen", systemImage: "trash") {
                    trial.cancel()
                    library.delete(id)
                }
            }
        }
    }

    private func loadButtons(_ id: LocalModelID) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                smallButton("Laden", systemImage: "arrow.down.circle") { downloadCandidate = id }
                smallButton("Aus Dateien", systemImage: "folder") { isPickingFile = true }
                    .disabled(library.isImporting)
            }
            note("Datei für den Import: \(id.spec.fileName)")
            if let error = library.importError {
                warning(error.message)
            }
        }
    }

    // MARK: - Was offline bereit ist

    private var readinessSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("Bereit für offline?")
            readiness("Deutsche Erkennung auf dem Gerät", LocalLumiSession.supportsGermanRecognition)
            readiness("Spracherkennung erlaubt", permission(SFSpeechRecognizer.authorizationStatus()))
            readiness("Mikrofon erlaubt", AudioSessionManager.microphoneAccess == .undetermined ? nil : AudioSessionManager.microphoneAccess == .granted)
            if store.mode == .localModel {
                readiness("Modell geladen und geprüft", library.readyURL(store.modelID) != nil)
            }
            if store.mode == .localModel { note("Stimme: \(voiceName ?? "wird gesucht"). Bessere Stimmen gibt es in den iPhone-Einstellungen unter Bedienungshilfen, Gesprochene Inhalte, Stimmen.") }
        }
    }

    private func permission(_ status: SFSpeechRecognizerAuthorizationStatus) -> Bool? {
        status == .notDetermined ? nil : status == .authorized
    }

    /// `nil`: wird erst beim ersten Gespräch gefragt
    private func readiness(_ title: String, _ isReady: Bool?) -> some View {
        Label {
            Text(isReady == nil ? "\(title): wird beim ersten Gespräch gefragt" : title)
                .font(LumiFont.nunito(15, weight: .semibold))
                .foregroundStyle(LumiColor.textWarmWhite)
        } icon: {
            Image(systemName: isReady == nil ? "questionmark.circle" : (isReady == true ? "checkmark.circle.fill" : "xmark.circle.fill"))
                .foregroundStyle(isReady == false ? LumiColor.alertCoral : LumiColor.lumiGold)
        }
        .accessibilityValue(isReady == nil ? "offen" : (isReady == true ? "bereit" : "fehlt"))
    }

    // MARK: - Vergleichssätze

    private var trialSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Fünf Vergleichssätze")
            Toggle(isOn: $store.showsTestPhrases) {
                note("Im Gespräch zum Antippen einblenden, auch online")
            }
            .tint(LumiColor.lumiGold)

            GlowingGlassButton(
                title: trial.isRunning ? "Läuft …" : "Offline still durchspielen",
                systemImage: "play.fill",
                size: .secondary,
                accessibilityHint: "Ohne Ton und ohne Mikrofon"
            ) {
                didCopy = false
                trial.start(modelID: library.readyURL(store.modelID) == nil ? nil : store.modelID)
            }
            .disabled(trial.isRunning)

            if let problem = trial.problem {
                warning(problem)
            }
            ForEach(trial.rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                    Text(row.phrase)
                        .font(LumiFont.nunito(16, weight: .heavy))
                        .foregroundStyle(LumiColor.lumiGold)
                    if let action = row.action {
                        note("App-Aktion: \(action)")
                    }
                    note("Lumi offline: \(row.prepared)")
                    if let model = row.model {
                        note("Modell: \(model)")
                        if let seconds = row.firstSentenceSeconds {
                            note(String(format: "Erster Satz nach %.1f s, %.0f Token pro Sekunde", locale: Locale(identifier: "de_DE"), seconds, row.tokensPerSecond ?? 0))
                        }
                    }
                }
            }
            if !trial.rows.isEmpty, !trial.isRunning {
                if let load = trial.loadSeconds, let memory = trial.memoryMegabytes {
                    note(String(format: "Laden: %.1f s. Speicher der App: %d MB.", locale: Locale(identifier: "de_DE"), load, memory))
                }
                smallButton(didCopy ? "Kopiert" : "Ergebnis kopieren", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = trial.report
                    didCopy = true
                }
            }
        }
    }

    // MARK: - Antwortzeiten aus Gesprächen

    @ViewBuilder
    private var measurementSection: some View {
        if !log.entries.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                heading("Antwortzeiten seit App-Start")
                ForEach(log.summaries) { summary in
                    note(String(
                        format: "%@: %d Antworten, meist %.1f s%@", locale: Locale(identifier: "de_DE"),
                        summary.mode, summary.count, summary.median,
                        summary.fallbacks > 0 ? ", davon \(summary.fallbacks) mit Ersatzsatz" : ""
                    ))
                }
                note("Vom letzten Wort bis Lumi spricht. Gespeichert wird nur die Zeit, nicht der Inhalt.")
                smallButton("Zeiten löschen", systemImage: "trash") { log.clear() }
            }
        }
    }

    // MARK: - Bausteine

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(LumiFont.nunito(17, weight: .heavy))
            .foregroundStyle(LumiColor.textWarmWhite)
            .padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(LumiFont.nunito(15, weight: .semibold))
            .foregroundStyle(LumiColor.textMutedStar)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(LumiFont.nunito(15, weight: .bold))
            .foregroundStyle(LumiColor.alertCoral)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func smallButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
        }
        .buttonStyle(LumiChipStyle(isSelected: false))
    }
}
