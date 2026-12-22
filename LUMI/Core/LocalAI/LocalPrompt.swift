import Foundation

/// Lumis Anweisung für das lokale Modell. Liegt als JSON im Bundle, damit der CI-Vergleich denselben Text benutzt.
struct LocalPrompt: Decodable, Sendable {
    struct Example: Decodable, Sendable {
        let kind: String
        let lumi: String
    }

    struct Sampling: Decodable, Sendable, Equatable {
        let temperature: Float
        let topK: Int32
        let topP: Float
        let minP: Float
        let repeatPenalty: Float
        let maxTokens: Int
        let maxStoryTokens: Int
    }

    let system: String
    let examples: [Example]
    let sampling: Sampling

    static let fileName = "lumi_lokal"

    static func load(from bundle: Bundle = .main) throws -> LocalPrompt {
        guard let url = bundle.url(forResource: fileName, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(LocalPrompt.self, from: Data(contentsOf: url))
    }

    /// Ein Stück des Prompts. Nur Vorlagen-Stücke dürfen Steuerzeichen des Modells enthalten;
    /// was das Kind sagt, wird immer als gewöhnlicher Text gelesen.
    struct Segment: Equatable, Sendable {
        let text: String
        let isTemplate: Bool
    }

    struct Turn: Equatable, Sendable {
        let child: String
        let lumi: String
    }

    func segments(
        template: LocalModelSpec.Template,
        age: Int,
        place: LumiPlace,
        history: [Turn],
        child: String,
        hint: String?
    ) -> [Segment] {
        let systemText = system.replacingOccurrences(of: "{{alter}}", with: String(age))
            + (place == .baumhaus ? "" : "\n\nIhr seid gerade \(place.herePhrase).")
        let past = examples.map { Turn(child: $0.kind, lumi: $0.lumi) } + history
        let question = hint.map { "\(child)\n(Hinweis für Lumi: \($0))" } ?? child

        var result: [Segment] = []
        func add(_ text: String, template: Bool) {
            result.append(Segment(text: text, isTemplate: template))
        }

        switch template {
        case .qwen3:
            add("<|im_start|>system\n", template: true)
            add(systemText, template: false)
            add("<|im_end|>\n", template: true)
            for turn in past {
                add("<|im_start|>user\n", template: true)
                add(turn.child, template: false)
                add("<|im_end|>\n<|im_start|>assistant\n", template: true)
                add(turn.lumi, template: false)
                add("<|im_end|>\n", template: true)
            }
            add("<|im_start|>user\n", template: true)
            add(question, template: false)
            // Leerer Denkblock: Qwen3 antwortet dann direkt, ohne lange „nachzudenken“.
            add("<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n", template: true)

        case .gemma3:
            add("<bos>", template: true)
            // Gemma kennt keine System-Rolle; die Anweisung steht vor der ersten Äußerung.
            var opening = systemText + "\n\n"
            for turn in past {
                add("<start_of_turn>user\n", template: true)
                add(opening + turn.child, template: false)
                opening = ""
                add("<end_of_turn>\n<start_of_turn>model\n", template: true)
                add(turn.lumi, template: false)
                add("<end_of_turn>\n", template: true)
            }
            add("<start_of_turn>user\n", template: true)
            add(opening + question, template: false)
            add("<end_of_turn>\n<start_of_turn>model\n", template: true)
        }
        return result
    }
}
