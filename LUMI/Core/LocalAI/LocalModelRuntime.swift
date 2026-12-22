import Foundation
import llama
import OSLog
import os

enum LocalModelError: Error, Equatable {
    case notEnoughMemory
    case loadFailed
    case notLoaded
    case promptTooLong
    case decodeFailed
}

struct LocalGenerationRequest: Sendable {
    let segments: [LocalPrompt.Segment]
    let sampling: LocalPrompt.Sampling
    let maxTokens: Int
    var seed: UInt32 = UInt32.random(in: 1...UInt32.max - 1)
}

struct LocalGenerationStats: Equatable, Sendable {
    let promptTokens: Int
    let reusedTokens: Int
    let generatedTokens: Int
    let firstTokenSeconds: Double
    let totalSeconds: Double

    var tokensPerSecond: Double {
        let writing = totalSeconds - firstTokenSeconds
        return generatedTokens > 1 && writing > 0 ? Double(generatedTokens - 1) / writing : 0
    }
}

enum LocalGenerationEvent: Equatable, Sendable {
    case text(String)
    case finished(LocalGenerationStats)
}

/// Austauschbar für Tests: Ein lokales Modell, das Text liefert. Es kann nichts anderes als Text liefern.
protocol LocalTextGenerating: AnyObject, Sendable {
    func load(_ spec: LocalModelSpec, from url: URL) async throws
    func generate(_ request: LocalGenerationRequest) -> AsyncThrowingStream<LocalGenerationEvent, Error>
    func unload()
}

/// Rechnet das Sprachmodell mit llama.cpp auf dem Gerät. Es ist immer höchstens ein Modell im Speicher:
/// Vor dem Laden eines anderen wird das alte freigegeben. Alle llama-Zeiger leben nur auf `queue`.
final class LocalModelRuntime: LocalTextGenerating, @unchecked Sendable {
    static let shared = LocalModelRuntime()

    static let contextTokens: UInt32 = 2048
    static let batchTokens = 512
    /// Platz neben den Modellgewichten: Gesprächsspeicher, Rechenpuffer und die App selbst
    static let memoryHeadroom: Int64 = 450_000_000

    private static let logger = Logger(subsystem: "de.lumi.app", category: "LocalModel")

    /// Abbruchzeichen einer laufenden Antwort, von jedem Thread aus setzbar.
    private final class CancelFlag: @unchecked Sendable {
        private let state = OSAllocatedUnfairLock(initialState: false)
        var isCancelled: Bool { state.withLock { $0 } }
        func cancel() { state.withLock { $0 = true } }
    }

    private let queue = DispatchQueue(label: "de.lumi.local-model", qos: .userInitiated)
    private let activeFlags = OSAllocatedUnfairLock<[CancelFlag]>(initialState: [])

    private var loadedID: LocalModelID?
    private var model: OpaquePointer?
    private var context: OpaquePointer?
    /// Schon verrechnete Token. Der gleiche Anfang (Lumis Anweisung) muss nicht jedes Mal neu gerechnet werden.
    private var cachedTokens: [llama_token] = []
    private var isBackendReady = false

    // MARK: - Laden

    func load(_ spec: LocalModelSpec, from url: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                continuation.resume(with: Result { try self.loadOnQueue(spec, url: url) })
            }
        }
    }

    /// Bricht laufende Antworten ab und gibt den Speicher frei.
    func unload() {
        cancelAll()
        queue.async { self.unloadOnQueue() }
    }

    /// Kennung des Modells im Speicher (für Anzeige und Tests).
    func currentModel() async -> LocalModelID? {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: self.loadedID) }
        }
    }

    private func loadOnQueue(_ spec: LocalModelSpec, url: URL) throws {
        if loadedID == spec.id, context != nil { return }
        unloadOnQueue()

        // 0 heißt „unbekannt“ (Simulator); dann entscheidet der Ladeversuch selbst.
        let available = Int64(os_proc_available_memory())
        if available > 0, available < spec.sizeBytes + Self.memoryHeadroom {
            Self.logger.error("Zu wenig Speicher für \(spec.id.rawValue, privacy: .public): \(available) Byte frei")
            throw LocalModelError.notEnoughMemory
        }

        if !isBackendReady {
            llama_log_set({ _, _, _ in }, nil)
            llama_backend_init()
            isBackendReady = true
        }

        var modelParameters = llama_model_default_params()
        modelParameters.load_mode = LLAMA_LOAD_MODE_MMAP
        #if targetEnvironment(simulator)
        modelParameters.n_gpu_layers = 0
        #else
        modelParameters.n_gpu_layers = -1
        #endif
        guard let model = llama_model_load_from_file(url.path, modelParameters) else {
            throw LocalModelError.loadFailed
        }

        var contextParameters = llama_context_default_params()
        contextParameters.n_ctx = Self.contextTokens
        contextParameters.n_batch = UInt32(Self.batchTokens)
        contextParameters.n_ubatch = UInt32(Self.batchTokens)
        contextParameters.n_seq_max = 1
        contextParameters.swa_full = true
        let threads = Int32(max(2, min(4, ProcessInfo.processInfo.activeProcessorCount - 2)))
        contextParameters.n_threads = threads
        contextParameters.n_threads_batch = threads
        guard let context = llama_init_from_model(model, contextParameters) else {
            llama_model_free(model)
            throw LocalModelError.loadFailed
        }
        self.model = model
        self.context = context
        loadedID = spec.id
        cachedTokens = []
    }

    private func unloadOnQueue() {
        if let context { llama_free(context) }
        if let model { llama_model_free(model) }
        context = nil
        model = nil
        loadedID = nil
        cachedTokens = []
    }

    private func cancelAll() {
        activeFlags.withLock { flags in
            flags.forEach { $0.cancel() }
        }
    }

    // MARK: - Antworten

    func generate(_ request: LocalGenerationRequest) -> AsyncThrowingStream<LocalGenerationEvent, Error> {
        let flag = CancelFlag()
        activeFlags.withLock { $0.append(flag) }
        return AsyncThrowingStream { continuation in
            continuation.onTermination = { _ in flag.cancel() }
            queue.async {
                defer {
                    self.activeFlags.withLock { flags in flags.removeAll { $0 === flag } }
                }
                do {
                    let stats = try self.run(request, flag: flag) { continuation.yield(.text($0)) }
                    continuation.yield(.finished(stats))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private func run(_ request: LocalGenerationRequest, flag: CancelFlag, emit: (String) -> Void) throws -> LocalGenerationStats {
        guard !flag.isCancelled else { throw CancellationError() }
        guard let model, let context, let vocab = llama_model_get_vocab(model) else { throw LocalModelError.notLoaded }
        let started = ContinuousClock.now

        var tokens: [llama_token] = []
        for segment in request.segments {
            tokens += try tokenize(segment, vocab: vocab)
        }
        guard !tokens.isEmpty, tokens.count + request.maxTokens < Int(Self.contextTokens) else {
            throw LocalModelError.promptTooLong
        }

        // Gemeinsamen Anfang behalten, den Rest verwerfen. Das letzte Token wird immer neu gerechnet.
        var keep = zip(cachedTokens, tokens).prefix { $0 == $1 }.count
        keep = min(keep, tokens.count - 1)
        if keep < cachedTokens.count {
            let memory = llama_get_memory(context)
            if !llama_memory_seq_rm(memory, 0, Int32(keep), -1) {
                llama_memory_clear(memory, true)
                keep = 0
            }
        }
        cachedTokens = Array(tokens.prefix(keep))

        guard let batch = llama_batch_ext_init(context) else { throw LocalModelError.decodeFailed }
        defer { llama_batch_ext_free(batch) }

        var next = keep
        while next < tokens.count {
            guard !flag.isCancelled else { throw CancellationError() }
            let end = min(next + Self.batchTokens, tokens.count)
            try decode(Array(tokens[next..<end]), needsOutput: end == tokens.count, batch: batch, context: context)
            next = end
        }

        guard let sampler = makeSampler(request, vocab: vocab) else { throw LocalModelError.decodeFailed }
        defer { llama_sampler_free(sampler) }

        var pendingBytes: [UInt8] = []
        var generated = 0
        var firstToken: Double?
        while generated < request.maxTokens {
            guard !flag.isCancelled else { throw CancellationError() }
            let token = llama_sampler_sample(sampler, context, -1)
            if firstToken == nil { firstToken = started.duration(to: .now).lumiSeconds }
            if llama_vocab_is_eog(vocab, token) { break }
            generated += 1
            pendingBytes += piece(token, vocab: vocab)
            // Umlaute können auf zwei Token verteilt sein: erst ausgeben, wenn die Zeichen vollständig sind.
            if let text = String(bytes: pendingBytes, encoding: .utf8) {
                pendingBytes.removeAll()
                if !text.isEmpty { emit(text) }
            } else if pendingBytes.count > 16 {
                pendingBytes.removeAll()
            }
            try decode([token], needsOutput: true, batch: batch, context: context)
        }

        return LocalGenerationStats(
            promptTokens: tokens.count,
            reusedTokens: keep,
            generatedTokens: generated,
            firstTokenSeconds: firstToken ?? 0,
            totalSeconds: started.duration(to: .now).lumiSeconds
        )
    }

    private func decode(_ tokens: [llama_token], needsOutput: Bool, batch: OpaquePointer, context: OpaquePointer) throws {
        llama_batch_ext_clear(batch)
        for (offset, token) in tokens.enumerated() {
            let index = llama_batch_ext_add_token(batch, 0, token)
            guard index >= 0 else { throw LocalModelError.decodeFailed }
            var position = llama_pos(cachedTokens.count + offset)
            guard llama_batch_ext_set_pos(batch, index, &position) else { throw LocalModelError.decodeFailed }
            _ = llama_batch_ext_set_output_logits(batch, index, needsOutput && offset == tokens.count - 1)
        }
        guard llama_process(context, LLAMA_PROCESS_TYPE_DECODE, batch) == 0 else {
            llama_memory_clear(llama_get_memory(context), true)
            cachedTokens = []
            throw LocalModelError.decodeFailed
        }
        cachedTokens += tokens
    }

    private func tokenize(_ segment: LocalPrompt.Segment, vocab: OpaquePointer) throws -> [llama_token] {
        let length = Int32(segment.text.utf8.count)
        guard length > 0 else { return [] }
        var tokens = [llama_token](repeating: 0, count: Int(length) + 8)
        let count = llama_tokenize(vocab, segment.text, length, &tokens, Int32(tokens.count), false, segment.isTemplate)
        guard count >= 0 else { throw LocalModelError.promptTooLong }
        return Array(tokens.prefix(Int(count)))
    }

    private func piece(_ token: llama_token, vocab: OpaquePointer) -> [UInt8] {
        var buffer = [CChar](repeating: 0, count: 128)
        let count = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, false)
        guard count > 0 else { return [] }
        return buffer.prefix(Int(count)).map { UInt8(bitPattern: $0) }
    }

    private func makeSampler(_ request: LocalGenerationRequest, vocab: OpaquePointer) -> UnsafeMutablePointer<llama_sampler>? {
        guard let chain = llama_sampler_chain_init(llama_sampler_chain_default_params()) else { return nil }
        let settings = request.sampling
        llama_sampler_chain_add(chain, llama_sampler_init_penalties(llama_vocab_n_tokens(vocab), 64, settings.repeatPenalty, 0, 0))
        llama_sampler_chain_add(chain, llama_sampler_init_top_k(settings.topK))
        llama_sampler_chain_add(chain, llama_sampler_init_top_p(settings.topP, 1))
        llama_sampler_chain_add(chain, llama_sampler_init_min_p(settings.minP, 1))
        llama_sampler_chain_add(chain, llama_sampler_init_temp(settings.temperature))
        llama_sampler_chain_add(chain, llama_sampler_init_dist(request.seed))
        return chain
    }
}

extension Duration {
    var lumiSeconds: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}

/// Wie viel Arbeitsspeicher die App gerade belegt (Anzeige im Testbereich).
enum MemoryFootprint {
    static func currentBytes() -> UInt64? {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : nil
    }
}
