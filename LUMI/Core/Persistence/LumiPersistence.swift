import Foundation
import OSLog
import SwiftData

/// Erzeugt den lokalen SwiftData-Speicher.
/// - Kein CloudKit (`cloudKitDatabase: .none`)
/// - Dateischutz `completeUnlessOpen` für Ordner und Datenbank-Dateien
/// - Ordner vom iCloud-/iTunes-Backup ausgenommen
enum LumiPersistence {
    static let schema = Schema([ChildProfile.self, ParentSettings.self, ConversationLog.self, ParentAlertRecord.self, StoryListenRecord.self])

    private static let logger = Logger(subsystem: "de.lumi.app", category: "Persistence")
    private static let directoryName = "LUMIStore"
    private static let storeFileName = "LUMI.store"

    static func makeContainer(inMemory: Bool = false) -> ModelContainer {
        if inMemory {
            return makeInMemoryContainer()
        }
        do {
            let directory = try preparedStoreDirectory()
            let configuration = ModelConfiguration(
                "LUMI",
                schema: schema,
                url: directory.appendingPathComponent(storeFileName),
                allowsSave: true,
                cloudKitDatabase: .none
            )
            let container = try ModelContainer(for: schema, configurations: [configuration])
            applyFileProtection(in: directory)
            return container
        } catch {
            logger.error("Lokaler Speicher konnte nicht geöffnet werden: \(error.localizedDescription, privacy: .public). Es wird ein flüchtiger Speicher verwendet.")
            return makeInMemoryContainer()
        }
    }

    /// Flüchtiger Speicher für Tests, Vorschauen und Screenshots.
    static func makeInMemoryContainer() -> ModelContainer {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Flüchtiger SwiftData-Speicher konnte nicht erzeugt werden: \(error)")
        }
    }

    private static func preparedStoreDirectory() throws -> URL {
        let fileManager = FileManager.default
        let applicationSupport = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        var directory = applicationSupport.appendingPathComponent(directoryName, isDirectory: true)
        if !fileManager.fileExists(atPath: directory.path) {
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.completeUnlessOpen]
            )
        }
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try directory.setResourceValues(resourceValues)
        return directory
    }

    /// Setzt den Dateischutz auch für bereits vorhandene Dateien (SQLite, -wal, -shm).
    /// Neue Dateien erben den Schutz des Ordners.
    private static func applyFileProtection(in directory: URL) {
        let fileManager = FileManager.default
        let attributes: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.completeUnlessOpen]
        do {
            try fileManager.setAttributes(attributes, ofItemAtPath: directory.path)
            for file in try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
                try fileManager.setAttributes(attributes, ofItemAtPath: file.path)
            }
        } catch {
            logger.error("Dateischutz konnte nicht gesetzt werden: \(error.localizedDescription, privacy: .public)")
        }
    }
}
