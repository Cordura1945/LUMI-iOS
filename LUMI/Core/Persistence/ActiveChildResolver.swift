import Foundation

/// Wer gerade mit Lumi spricht. Kinder wählen nichts aus: Die App nimmt das Profil, das die Eltern
/// zuletzt im Elternbereich gewählt haben, sonst das Kind des letzten Gesprächs, sonst das erste Profil.
///
/// Gespeichert wird nur die zufällige Profil-ID, lokal in den `UserDefaults` dieses Geräts.
@MainActor
struct ActiveChildResolver {
    static let defaultsKey = "lumi.activeChildID"

    private let store: LocalMemoryStore
    private let defaults: UserDefaults

    init(store: LocalMemoryStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.defaults = defaults
    }

    /// Von den Eltern gewähltes Kind (auch wenn das Profil inzwischen gelöscht wurde).
    var preferredChildID: UUID? {
        defaults.string(forKey: Self.defaultsKey).flatMap(UUID.init(uuidString:))
    }

    /// Merkt sich das Kind, das ab jetzt mit Lumi spricht (`nil` = automatisch).
    func setPreferredChildID(_ id: UUID?) {
        if let id {
            defaults.set(id.uuidString, forKey: Self.defaultsKey)
        } else {
            defaults.removeObject(forKey: Self.defaultsKey)
        }
    }

    /// Liefert das Kind, das jetzt mit Lumi spricht, oder `nil`, wenn es noch kein Profil gibt.
    func resolve() throws -> UUID? {
        let profiles = try store.profiles()
        guard !profiles.isEmpty else { return nil }
        let knownIDs = Set(profiles.map(\.id))

        if let preferred = preferredChildID, knownIDs.contains(preferred) {
            return preferred
        }
        // `conversations()` ist nach Startzeit absteigend sortiert.
        if let lastTalked = try store.conversations().first(where: { knownIDs.contains($0.childID) })?.childID {
            return lastTalked
        }
        return profiles.first?.id
    }
}
