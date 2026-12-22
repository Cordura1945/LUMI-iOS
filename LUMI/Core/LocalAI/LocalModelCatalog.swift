import Foundation

enum LocalModelID: String, CaseIterable, Identifiable, Codable, Sendable {
    case gemma3_1b = "gemma3-1b"
    case qwen3_1_7b = "qwen3-1.7b"
    case qwen3_0_6b = "qwen3-0.6b"

    var id: String { rawValue }
    var spec: LocalModelSpec { LocalModelCatalog.spec(self) }
}

/// Genau eine bekannte Modelldatei. Größe und Prüfsumme stehen fest, damit nichts anderes geladen werden kann.
struct LocalModelSpec: Equatable, Sendable, Identifiable {
    enum Template: Equatable, Sendable {
        case qwen3
        case gemma3
    }

    let id: LocalModelID
    let title: String
    let verdict: String
    let license: String
    let fileName: String
    let sizeBytes: Int64
    let sha256: String
    let downloadURL: URL
    let template: Template

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

enum LocalModelCatalog {
    /// Ergebnis des CI-Vergleichs mit Lumis Prompt vom 22.12.2026 (siehe OFFLINE-TEST.md)
    static let recommended = LocalModelID.gemma3_1b

    static var all: [LocalModelSpec] { LocalModelID.allCases.map(spec) }

    static func spec(_ id: LocalModelID) -> LocalModelSpec {
        switch id {
        case .gemma3_1b:
            LocalModelSpec(
                id: id,
                title: "Gemma 3 1B",
                verdict: "Zuerst testen: klein, zügig, meist sauberes Deutsch.",
                license: "Es gelten Googles Gemma-Nutzungsbedingungen.",
                fileName: "gemma-3-1b-it-Q4_K_M.gguf",
                sizeBytes: 806_058_240,
                sha256: "8ccc5cd1f1b3602548715ae25a66ed73fd5dc68a210412eea643eb20eb75a135",
                downloadURL: url("ggml-org/gemma-3-1b-it-GGUF", "f9c28bcd85737ffc5aef028638d3341d49869c27", "gemma-3-1b-it-Q4_K_M.gguf"),
                template: .gemma3
            )
        case .qwen3_1_7b:
            LocalModelSpec(
                id: id,
                title: "Qwen3 1.7B",
                verdict: "Größer und langsamer. Geht besser auf Lumis Vorgaben ein, erfindet aber manchmal etwas.",
                license: "Lizenz: Apache 2.0",
                fileName: "Qwen3-1.7B-Q4_K_M.gguf",
                sizeBytes: 1_282_439_264,
                sha256: "d2387ca2dbfee2ffabce7120d3770dadca0b293052bc2f0e138fdc940d9bc7b5",
                downloadURL: url("ggml-org/Qwen3-1.7B-GGUF", "daeb8e2d528a760970442092f6bf1e55c3b659eb", "Qwen3-1.7B-Q4_K_M.gguf"),
                template: .qwen3
            )
        case .qwen3_0_6b:
            LocalModelSpec(
                id: id,
                title: "Qwen3 0.6B",
                verdict: "Am schnellsten, aber das Deutsch ist oft unverständlich. Nur zum Vergleich.",
                license: "Lizenz: Apache 2.0",
                fileName: "Qwen3-0.6B-Q4_0.gguf",
                sizeBytes: 428_970_080,
                sha256: "da2572f16c06133561ce56accaa822216f2391ef4d37fba427801cd6736417d4",
                downloadURL: url("ggml-org/Qwen3-0.6B-GGUF", "afe8ad3577aa22500b3cd1c880f153b3b0e1cae8", "Qwen3-0.6B-Q4_0.gguf"),
                template: .qwen3
            )
        }
    }

    /// Feste Version der Datei, nicht „main“.
    private static func url(_ repository: String, _ revision: String, _ file: String) -> URL {
        URL(string: "https://huggingface.co/\(repository)/resolve/\(revision)/\(file)")!
    }
}
