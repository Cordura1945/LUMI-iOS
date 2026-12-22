import Foundation

/// Fragt das lokale Modell und gibt nur geprüfte, ganze Sätze weiter.
/// Wird vom Gespräch und vom stillen Testlauf im Elternbereich gemeinsam benutzt.
struct LocalAnswerer: Sendable {
    enum Event: Equatable, Sendable {
        case sentence(String)
        case finished(LocalGenerationStats?)
    }

    let runtime: LocalTextGenerating
    let spec: LocalModelSpec
    let prompt: LocalPrompt
    let age: Int

    func answer(
        to child: String,
        knowledge: String? = nil,
        place: LumiPlace,
        history: [LocalPrompt.Turn],
        limit: LumiReplyGuard.Limit = .talk
    ) -> AsyncThrowingStream<Event, Error> {
        let segments = prompt.segments(
            template: spec.template, age: age, place: place, history: history,
            child: String(child.prefix(Self.maxChildCharacters)), knowledge: knowledge
        )
        let request = LocalGenerationRequest(
            segments: segments,
            sampling: prompt.sampling,
            maxTokens: limit == .story ? prompt.sampling.maxStoryTokens : prompt.sampling.maxTokens
        )
        let runtime = runtime
        return AsyncThrowingStream { continuation in
            let task = Task {
                var splitter = SentenceSplitter()
                var spoken: [String] = []
                var words = 0
                var stats: LocalGenerationStats?

                /// `false`: Antwort hier beenden
                func deliver(_ raw: String) -> Bool {
                    switch LumiReplyGuard.check(raw) {
                    case .skip:
                        return true
                    case .stop:
                        return false
                    case .say(let sentence):
                        let count = sentence.split(separator: " ").count
                        if !spoken.isEmpty, words + count > limit.words { return false }
                        // Kleine Modelle wiederholen sich gern
                        if spoken.contains(sentence) { return false }
                        spoken.append(sentence)
                        words += count
                        continuation.yield(.sentence(sentence))
                        return spoken.count < limit.sentences
                    }
                }

                do {
                    var goesOn = true
                    stream: for try await event in runtime.generate(request) {
                        switch event {
                        case .text(let text):
                            for sentence in splitter.feed(text) where !deliver(sentence) {
                                goesOn = false
                                break stream
                            }
                        case .finished(let result):
                            stats = result
                        }
                    }
                    try Task.checkCancellation()
                    if goesOn, let rest = splitter.finish(keepFragment: spoken.isEmpty) {
                        _ = deliver(rest)
                    }
                    continuation.yield(.finished(stats))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static let maxChildCharacters = 240
}
