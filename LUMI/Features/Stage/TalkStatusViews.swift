import SwiftUI

/// Unauffällig oben links: Mikrofon offen oder zu, und jederzeit „Pause“. Bilder statt Wörter, denn Kinder lesen noch nicht.
/// Darunter klein für Erwachsene, ob Lumi gerade offline oder online spricht.
struct TalkStatusPill: View {
    let model: AwakeLumiModel
    let onStop: () -> Void

    var body: some View {
        if model.mode == .talking, let conversation = model.conversation {
            VStack(alignment: .leading, spacing: 6) {
                Button(action: onStop) {
                    HStack(spacing: 14) {
                        Image(systemName: symbol(conversation))
                            .font(.system(size: 21, weight: .bold))
                            .foregroundStyle(conversation.isMicrophoneOpen ? LumiColor.lumiGold : .white.opacity(0.75))
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 26)
                        Image(systemName: "pause.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .padding(.horizontal, 18)
                    .frame(minHeight: LumiMetrics.minTouchTarget)
                    .background(LumiColor.nightSkyDeep.opacity(0.5), in: Capsule())
                    .overlay(Capsule().stroke(conversation.isMicrophoneOpen ? LumiColor.lumiGold : .white.opacity(0.2), lineWidth: 1.5))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .animation(.easeInOut(duration: 0.25), value: conversation.isMicrophoneOpen)
                .accessibilityLabel(conversation.isMicrophoneOpen ? "Lumi hört zu, Mikrofon an" : "Mikrofon aus")
                .accessibilityHint("Beendet das Gespräch")

                TalkModeBadge(text: conversation.mode.badge, isOnline: conversation.mode.isOnline)
            }
        }
    }

    private func symbol(_ conversation: ConversationModel) -> String {
        if conversation.isMicrophoneOpen { return "mic.fill" }
        if conversation.mode.usesTapInput { return "hand.tap.fill" }
        return conversation.activity == .lumiThinking ? "ellipsis" : "speaker.wave.2.fill"
    }
}

/// „Offline · Gemma 3 1B“ oder deutlich abgesetzt „Online · ElevenLabs“
struct TalkModeBadge: View {
    let text: String
    let isOnline: Bool

    var body: some View {
        Label(text, systemImage: isOnline ? "wifi" : "iphone")
            .font(LumiFont.nunito(12, weight: .bold))
            .foregroundStyle(isOnline ? LumiColor.nightSkyDeep : .white.opacity(0.85))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(isOnline ? LumiColor.lumiAmber : LumiColor.nightSkyDeep.opacity(0.62), in: Capsule())
            .accessibilityLabel("Gesprächsart: \(text)")
    }
}

/// Große Flächen zum Antippen, wenn Lumi nicht zuhören kann. Läuft ein Rätsel, sind es die Antworten.
struct TapTalkBar: View {
    let conversation: ConversationModel

    private struct Choice: Identifiable {
        let title: String
        let systemImage: String
        let sentence: String
        var id: String { title }
    }

    private static let wishes = [
        Choice(title: "Rätsel", systemImage: "questionmark.bubble.fill", sentence: "Ich möchte ein Rätsel"),
        Choice(title: "Geschichte", systemImage: "book.fill", sentence: "Erzähl eine Geschichte"),
        Choice(title: "Laterne", systemImage: "lightbulb.fill", sentence: "Mach die Laterne an"),
        Choice(title: "Gute Nacht", systemImage: "moon.zzz.fill", sentence: "Gute Nacht")
    ]

    private var choices: [Choice] {
        conversation.riddleChoices.isEmpty
            ? Self.wishes
            : conversation.riddleChoices.map { Choice(title: $0, systemImage: "hand.tap.fill", sentence: $0) }
    }

    var body: some View {
        // Eine flache Reihe, damit Blatt, Bach und Lumi sichtbar und antippbar bleiben
        HStack(spacing: 8) {
            ForEach(choices) { choice in
                Button {
                    conversation.say(choice.sentence)
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: choice.systemImage)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(LumiColor.lumiGold)
                        Text(choice.title)
                            .font(LumiFont.nunito(14, weight: .heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, minHeight: 66)
                    .background(LumiColor.nightSkyDeep.opacity(0.66), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(LumiColor.lumiGold.opacity(0.5), lineWidth: 1.5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: 380)
        .disabled(conversation.phase != .live)
    }
}

/// Die fünf festen Vergleichssätze zum Antippen, in jedem Modus gleich. Nur sichtbar, wenn im Elternbereich eingeschaltet.
struct TestPhraseBar: View {
    let conversation: ConversationModel

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(ComparisonPhrases.all, id: \.self) { phrase in
                    Button {
                        conversation.say(phrase)
                    } label: {
                        Text(phrase)
                            .font(LumiFont.nunito(14, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(LumiColor.nightSkyDeep.opacity(0.7), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .disabled(conversation.phase != .live)
    }
}
