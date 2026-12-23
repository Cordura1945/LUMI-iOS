import Foundation
import Observation

/// Kleine Fundstücke, die Lumi von unterwegs mitbringt. Kein Punktestand: Sie stehen einfach im Regal,
/// und Lumi erzählt, woher sie stammen. Gespeichert wird nur auf dem Gerät.
enum LumiSouvenir: String, CaseIterable, Identifiable, Sendable {
    case feder, kiesel, schluessel, sternenglas, gloeckchen

    var id: String { rawValue }

    var imageName: String {
        switch self {
        case .feder: "Feder"
        case .kiesel: "Kiesel"
        case .schluessel: "Schluessel"
        case .sternenglas: "Sternenglas"
        case .gloeckchen: "Gloeckchen"
        }
    }

    var title: String {
        switch self {
        case .feder: "Feder"
        case .kiesel: "Stein"
        case .schluessel: "Schlüssel"
        case .sternenglas: "Sternenglas"
        case .gloeckchen: "Glöckchen"
        }
    }

    /// Lumis Satz dazu
    var momentID: String {
        switch self {
        case .feder: "andenken_feder"
        case .kiesel: "andenken_kiesel"
        case .schluessel: "andenken_schluessel"
        case .sternenglas: "andenken_sternglas"
        case .gloeckchen: "geschenk_glocke"
        }
    }

    var sound: LumiSounds.Sound {
        switch self {
        case .feder: .wusch
        case .kiesel: .klopf
        case .schluessel: .ton6
        case .sternenglas: .glitzer
        case .gloeckchen: .schellen
        }
    }
}

@MainActor
@Observable
final class LumiShelf {
    static let key = "lumi.souvenirs"
    private(set) var found: [LumiSouvenir]
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        found = (defaults.stringArray(forKey: Self.key) ?? []).compactMap(LumiSouvenir.init(rawValue:))
    }

    /// `true`, wenn das Fundstück neu ist.
    @discardableResult
    func add(_ souvenir: LumiSouvenir) -> Bool {
        guard !found.contains(souvenir) else { return false }
        found.append(souvenir)
        defaults.set(found.map(\.rawValue), forKey: Self.key)
        return true
    }
}
