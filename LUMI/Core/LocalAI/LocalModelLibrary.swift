import CryptoKit
import Foundation
import Observation
import OSLog
import UIKit

enum LocalModelFileError: Error, Equatable {
    case unknownFile
    case wrongChecksum
    case notEnoughStorage
    case unreadable
    case downloadFailed

    var message: String {
        switch self {
        case .unknownFile: "Diese Datei gehört zu keinem der drei Modelle. Bitte genau die genannte Datei verwenden."
        case .wrongChecksum: "Die Prüfsumme stimmt nicht. Die Datei ist beschädigt oder verändert und wurde nicht übernommen."
        case .notEnoughStorage: "Auf dem iPhone ist nicht genug Speicherplatz frei."
        case .unreadable: "Die Datei konnte nicht gelesen werden."
        case .downloadFailed: "Der Download hat nicht geklappt. Bitte WLAN prüfen und noch einmal versuchen."
        }
    }
}

/// Modelldateien auf dem Gerät. Sie kommen nur auf ausdrücklichen Wunsch im Elternbereich herein,
/// aus „Dateien“ oder per Download, und werden erst nach bestandener Prüfsumme übernommen.
@MainActor
@Observable
final class LocalModelLibrary {
    enum State: Equatable {
        case missing
        case downloading(Double)
        case verifying
        case ready
        case failed(LocalModelFileError)
    }

    static let shared = LocalModelLibrary()

    private(set) var states: [LocalModelID: State] = [:]
    private(set) var isImporting = false
    private(set) var importError: LocalModelFileError?

    @ObservationIgnored private let directory: URL
    @ObservationIgnored private var downloads: [LocalModelID: ModelDownload] = [:]
    private static let logger = Logger(subsystem: "de.lumi.app", category: "ModelLibrary")

    init(directory: URL? = nil) {
        self.directory = directory ?? URL.applicationSupportDirectory.appending(path: "LumiModelle", directoryHint: .isDirectory)
        prepareDirectory()
        refresh()
    }

    func state(_ id: LocalModelID) -> State { states[id] ?? .missing }

    /// Adresse der geprüften Datei oder `nil`, wenn das Modell fehlt.
    func readyURL(_ id: LocalModelID) -> URL? {
        let url = fileURL(id)
        return Self.fileSize(url) == id.spec.sizeBytes ? url : nil
    }

    private func fileURL(_ id: LocalModelID) -> URL {
        directory.appending(path: id.spec.fileName)
    }

    private func refresh() {
        for id in LocalModelID.allCases {
            states[id] = readyURL(id) == nil ? .missing : .ready
        }
    }

    private func prepareDirectory() {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // Große, jederzeit neu ladbare Dateien gehören nicht ins Backup.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var url = directory
            try url.setResourceValues(values)
            // Reste eines abgebrochenen Imports
            for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) where file.pathExtension == "teil" {
                try? FileManager.default.removeItem(at: file)
            }
        } catch {
            Self.logger.error("Modellordner nicht bereit: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Import aus „Dateien“

    func importFile(_ url: URL) async {
        guard !isImporting else { return }
        isImporting = true
        importError = nil
        defer { isImporting = false }

        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        guard let size = Self.fileSize(url) else {
            importError = .unreadable
            return
        }
        guard let spec = LocalModelCatalog.all.first(where: { $0.sizeBytes == size }) else {
            importError = .unknownFile
            return
        }
        guard hasStorage(for: spec) else {
            importError = .notEnoughStorage
            return
        }
        let staging = stagingURL(spec.id)
        states[spec.id] = .verifying
        do {
            try await Task.detached(priority: .userInitiated) {
                try Self.coordinatedCopy(from: url, to: staging)
            }.value
        } catch {
            try? FileManager.default.removeItem(at: staging)
            importError = .unreadable
            refresh()
            return
        }
        importError = await install(staging, as: spec)
    }

    // MARK: - Download

    func download(_ id: LocalModelID) {
        guard downloads[id] == nil, state(id) != .ready, state(id) != .verifying else { return }
        let spec = id.spec
        guard hasStorage(for: spec) else {
            states[id] = .failed(.notEnoughStorage)
            return
        }
        states[id] = .downloading(0)
        setKeepsScreenOn(true)
        let download = ModelDownload(
            url: spec.downloadURL,
            destination: stagingURL(id),
            onProgress: { [weak self] fraction in
                Task { @MainActor in
                    guard let self, self.downloads[id] != nil else { return }
                    self.states[id] = .downloading(fraction)
                }
            },
            onFinish: { [weak self] file in
                Task { @MainActor in await self?.downloadFinished(id, file: file) }
            }
        )
        downloads[id] = download
        download.start()
    }

    func cancelDownload(_ id: LocalModelID) {
        downloads.removeValue(forKey: id)?.cancel()
        states[id] = .missing
        setKeepsScreenOn(false)
    }

    private func downloadFinished(_ id: LocalModelID, file: URL?) async {
        guard downloads.removeValue(forKey: id) != nil else {
            if let file { try? FileManager.default.removeItem(at: file) }
            return
        }
        if let file {
            states[id] = .verifying
            await install(file, as: id.spec)
        } else {
            states[id] = .failed(.downloadFailed)
        }
        setKeepsScreenOn(false)
    }

    private func setKeepsScreenOn(_ isOn: Bool) {
        UIApplication.shared.isIdleTimerDisabled = isOn || !downloads.isEmpty
    }

    // MARK: - Prüfen, Übernehmen, Löschen

    /// Übernimmt die Datei nur, wenn Größe und SHA-256 genau stimmen.
    @discardableResult
    func install(_ staging: URL, as spec: LocalModelSpec) async -> LocalModelFileError? {
        states[spec.id] = .verifying
        let checksum = await Task.detached(priority: .userInitiated) { Self.sha256(of: staging) }.value
        guard Self.fileSize(staging) == spec.sizeBytes, checksum == spec.sha256 else {
            try? FileManager.default.removeItem(at: staging)
            states[spec.id] = .failed(.wrongChecksum)
            return .wrongChecksum
        }
        do {
            let target = fileURL(spec.id)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: staging, to: target)
            states[spec.id] = .ready
            return nil
        } catch {
            try? FileManager.default.removeItem(at: staging)
            states[spec.id] = .failed(.unreadable)
            return .unreadable
        }
    }

    func delete(_ id: LocalModelID) {
        LocalModelRuntime.shared.unload()
        try? FileManager.default.removeItem(at: fileURL(id))
        states[id] = .missing
    }

    private func stagingURL(_ id: LocalModelID) -> URL {
        directory.appending(path: "\(id.rawValue)-\(UUID().uuidString).teil")
    }

    private func hasStorage(for spec: LocalModelSpec) -> Bool {
        guard let free = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage, free > 0
        else { return true }
        return free > spec.sizeBytes + 300_000_000
    }

    nonisolated static func fileSize(_ url: URL) -> Int64? {
        // Frisch lesen: URL merkt sich Eigenschaften sonst.
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value
    }

    nonisolated static func sha256(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let isDone: Bool? = autoreleasepool {
                do {
                    guard let block = try handle.read(upToCount: 4 << 20), !block.isEmpty else { return true }
                    hasher.update(data: block)
                    return false
                } catch {
                    return nil
                }
            }
            guard let isDone else { return nil }
            if isDone { break }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Liest auch Dateien, die iCloud erst noch herunterladen muss.
    private nonisolated static func coordinatedCopy(from source: URL, to target: URL) throws {
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordinationError) { readable in
            do {
                try FileManager.default.copyItem(at: readable, to: target)
            } catch {
                copyError = error
            }
        }
        if let error = coordinationError ?? copyError { throw error }
    }
}

/// Ein ausdrücklich gestarteter Download über WLAN. Es wird nur die Modelldatei angefragt, sonst nichts übertragen.
private final class ModelDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let url: URL
    private let destination: URL
    private let onProgress: @Sendable (Double) -> Void
    private let onFinish: @Sendable (URL?) -> Void
    private var session: URLSession?
    private var savedFile: URL?
    private var lastPercent = -1

    init(url: URL, destination: URL, onProgress: @escaping @Sendable (Double) -> Void, onFinish: @escaping @Sendable (URL?) -> Void) {
        self.url = url
        self.destination = destination
        self.onProgress = onProgress
        self.onFinish = onFinish
    }

    func start() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = false
        configuration.timeoutIntervalForRequest = 60
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        self.session = session
        session.downloadTask(with: url).resume()
    }

    func cancel() {
        session?.invalidateAndCancel()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let percent = Int(totalBytesWritten * 100 / totalBytesExpectedToWrite)
        guard percent != lastPercent else { return }
        lastPercent = percent
        onProgress(Double(percent) / 100)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard (downloadTask.response as? HTTPURLResponse)?.statusCode == 200 else { return }
        if (try? FileManager.default.moveItem(at: location, to: destination)) != nil {
            savedFile = destination
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        onFinish(error == nil ? savedFile : nil)
        session.finishTasksAndInvalidate()
    }
}
