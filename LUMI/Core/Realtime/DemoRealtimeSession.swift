import Foundation

/// Offline-Lumi für Simulator, CI-Screenshots und Tests: kein Netz, kein Mikrofon, kein Token.
/// Spielt kurze, feste Gesprächsbausteine ab und nutzt dieselben Tool-Calls wie das echte Modell.
@MainActor
final class DemoRealtimeSession: LumiRealtimeSession {
    enum Scene: String {
        /// Begrüßung, danach hört Lumi zu
        case greeting
        /// Begrüßung, danach ein gesprochenes Rätsel
        case riddle
        /// Begrüßung, danach startet Lumi eine Nest-Geschichte
        case story
        /// Begrüßung, danach der Eltern-Hinweis
        case alert
        /// Begrüßung, danach Gute Nacht und Gesprächsende
        case goodnight
    }

    var onUpdate: ((RealtimeUpdate) -> Void)?
    var toolHandler: ((LumiToolCall) -> String)?
    /// Die Demo hat keinen Ton; Lumis Schnabel plaudert dann von selbst.
    var onVoiceLevel: ((Double) -> Void)?

    private let scene: Scene
    private let speakingSecondsPerWord: Double
    private var script: Task<Void, Never>?
    private var isStopped = false

    init(scene: Scene = .greeting, speakingSecondsPerWord: Double = 0.08) {
        self.scene = scene
        self.speakingSecondsPerWord = speakingSecondsPerWord
    }

    func start() async throws {
        try await Task.sleep(for: .milliseconds(400))
        guard !isStopped else { return }
        onUpdate?(.connected)
        run {
            await $0.say(
                "Huhu, schön, dass du da bist! Ich bin Lumi, die kleine Eule mit der Laterne. Möchtest du heute eine Geschichte hören oder lieber ein lustiges Rätsel raten?",
                tools: [.setMood(.hello)]
            )
            switch $0.scene {
            case .greeting:
                break
            case .riddle:
                await $0.say(
                    "Pass gut auf, hier kommt mein Rätsel: Ich habe lange Ohren und hoppele über die Wiese. Wer bin ich wohl?",
                    tools: [.setMood(.thinking)]
                )
            case .story:
                await $0.say(
                    "Oh ja, kuschel dich ein. Ich erzähle dir von Fips, dem kleinen Sternenkäfer.",
                    tools: [.setMood(.sleepy), .playNestStory(storyID: "fips")]
                )
            case .alert:
                await $0.say(
                    "Oh, das klingt, als ob dir etwas wehtut. Das tut mir leid. Bitte geh gleich zu Mama oder Papa und zeig es ihnen. Ich warte hier auf dich.",
                    tools: [.setMood(.comfort), .alertParents(category: .pain, note: "Kind sagt, das Knie tut weh.")]
                )
            case .goodnight:
                await $0.say(
                    "Gute Nacht, mein Schatz. Kuschel dich ganz fest in deine Decke. Meine Laterne leuchtet leise für dich, und morgen erzählen wir weiter.",
                    tools: [.setMood(.sleepy), .triggerGoodnight]
                )
            }
        }
    }

    func sendChildText(_ text: String) {
        interruptLumi()
        let lowered = text.lowercased()
        run { session in
            if lowered.contains("gute nacht") {
                await session.say(
                    "Gute Nacht, mein Schatz. Kuschel dich ganz fest in deine Decke. Meine Laterne leuchtet leise für dich, und morgen erzählen wir weiter. Schlaf schön.",
                    tools: [.setMood(.sleepy), .triggerGoodnight]
                )
            } else if lowered.contains("rätsel") {
                await session.say(
                    "Juhu, ein Rätsel! Hör gut zu: Ich habe lange Ohren und hoppele über die Wiese. Wer bin ich wohl?",
                    tools: [.setMood(.thinking)]
                )
            } else if lowered.contains("hase") {
                await session.say(
                    "Ja, genau richtig! Es ist der Hase. Du hast toll geraten, ich bin richtig stolz auf dich. Möchtest du noch ein Rätsel oder lieber eine Geschichte?",
                    tools: [.setMood(.happy)]
                )
            } else if lowered.contains("geschichte") {
                await session.say(
                    "Oh ja, kuschel dich ein. Ich erzähle dir von Fips, dem kleinen Sternenkäfer.",
                    tools: [.setMood(.sleepy), .playNestStory(storyID: "fips")]
                )
            } else {
                await session.say(
                    "Oh, das ist ein schöner Gedanke! Weißt du was? Das nehmen wir gleich mit in unsere Geschichte. Was soll als Nächstes passieren?",
                    tools: [.setMood(.happy)]
                )
            }
        }
    }

    /// Die Demo hat keine KI, Hinweise verfallen.
    func sendContext(_ note: LumiNote) {}

    func sendSystemNote(_ note: LumiNote) {
        run { session in
            await session.say(
                "Unsere Zeit ist für heute fast um. Das war ein wunderschönes Gespräch mit dir. Schlaf gut und träum etwas Schönes. Bis bald!",
                tools: [.setMood(.sleepy), .triggerGoodnight]
            )
        }
    }

    func interruptLumi() {
        script?.cancel()
        script = nil
    }

    func stop() {
        isStopped = true
        interruptLumi()
    }

    // MARK: - Ablauf

    private func run(_ body: @escaping @MainActor (DemoRealtimeSession) async -> Void) {
        script?.cancel()
        script = Task { [weak self] in
            guard let self else { return }
            await body(self)
        }
    }

    private func say(_ text: String, tools: [LumiToolCall]) async {
        guard !Task.isCancelled, !isStopped else { return }
        for tool in tools {
            _ = toolHandler?(tool)
        }
        onUpdate?(.lumiStartedSpeaking)
        onUpdate?(.lumiText(text))
        let words = Double(text.split(separator: " ").count)
        try? await Task.sleep(for: .seconds(max(1.5, words * speakingSecondsPerWord)))
        guard !Task.isCancelled, !isStopped else { return }
        onUpdate?(.lumiFinishedSpeaking)
    }
}
