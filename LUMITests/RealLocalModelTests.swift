import XCTest
@testable import LUMI

/// Lädt echte Modelldateien und lässt sie antworten. Läuft nur, wenn `LUMI_MODEL_DIR` auf einen Ordner
/// mit den Dateien zeigt (CI: TEST_RUNNER_LUMI_MODEL_DIR). Simulator, reine CPU: keine iPhone-Zeiten.
@MainActor
final class RealLocalModelTests: XCTestCase {
    private func source(_ id: LocalModelID) throws -> URL {
        guard let folder = ProcessInfo.processInfo.environment["LUMI_MODEL_DIR"] else { throw XCTSkip("Kein Modellordner") }
        let url = URL(filePath: folder).appending(path: id.spec.fileName)
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("\(id.rawValue) fehlt") }
        return url
    }

    func testImportVerifyLoadAnswerAndSwitchModels() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = LocalModelLibrary(directory: folder)
        let runtime = LocalModelRuntime()
        let prompt = try LocalPrompt.load()

        // Kleinstes zuerst
        let only = ProcessInfo.processInfo.environment["LUMI_MODEL_ONLY"].flatMap(LocalModelID.init(rawValue:))
        let phrases = only == nil ? ComparisonPhrases.all + ["Mein Turm ist umgefallen"] : ["Mein Turm ist umgefallen"]
        for id in only.map({ [$0] }) ?? [.qwen3_0_6b, .gemma3_1b, .qwen3_1_7b] {
            await library.importFile(try source(id))
            XCTAssertNil(library.importError)
            let url = try XCTUnwrap(library.readyURL(id))

            try await runtime.load(id.spec, from: url)
            let loaded = await runtime.currentModel()
            XCTAssertEqual(loaded, id, "Immer nur das gewählte Modell im Speicher")

            let answerer = LocalAnswerer(runtime: runtime, spec: id.spec, prompt: prompt, age: 4)
            var reused: [Int] = []
            for phrase in phrases {
                let reply = LocalLumiDialogue.reply(to: phrase)
                guard reply.isOpen else { continue }
                var sentences: [String] = []
                let started = ContinuousClock.now
                for try await event in answerer.answer(to: phrase, knowledge: reply.knowledge, place: .baumhaus, history: []) {
                    switch event {
                    case .sentence(let sentence): sentences.append(sentence)
                    case .finished(let stats): if let stats { reused.append(stats.reusedTokens) }
                    }
                }
                print("LOKALE-KI \(id.rawValue) | \(phrase) | \(sentences.isEmpty ? "ERSATZ: " + reply.text : sentences.joined(separator: " ")) | \(String(format: "%.1f s", started.duration(to: .now).lumiSeconds))")
                fflush(stdout)
            }
            XCTAssertTrue(reused.dropFirst().allSatisfy { $0 > 50 }, "Lumis Anweisung muss wiederverwendet werden: \(reused)")
        }

        runtime.unload()
        let afterUnload = await runtime.currentModel()
        XCTAssertNil(afterUnload)
    }

    func testUnloadStopsARunningAnswer() async throws {
        let id = LocalModelID.qwen3_0_6b
        let runtime = LocalModelRuntime()
        try await runtime.load(id.spec, from: try source(id))
        let prompt = try LocalPrompt.load()
        let segments = prompt.segments(template: id.spec.template, age: 4, place: .baumhaus, history: [], child: "Erzähl mir ganz viel")
        var pieces = 0
        do {
            for try await _ in runtime.generate(LocalGenerationRequest(segments: segments, sampling: prompt.sampling, maxTokens: 400)) {
                pieces += 1
                if pieces == 2 { runtime.unload() }
            }
        } catch {}
        XCTAssertLessThan(pieces, 60)
        let current = await runtime.currentModel()
        XCTAssertNil(current)
    }
}
