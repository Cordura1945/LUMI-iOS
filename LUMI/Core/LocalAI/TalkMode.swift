import Foundation
import Observation

/// Die drei Gesprächsarten des Vergleichs. Umgeschaltet wird nur im Elternbereich.
enum TalkMode: String, CaseIterable, Identifiable, Sendable {
    /// Geprüfte, fest vorbereitete Antworten. Vergleichsbasis, komplett auf dem Gerät.
    case prepared
    /// Lokales Sprachmodell formuliert freie Antworten, komplett auf dem Gerät.
    case localModel = "local_model"
    /// Bestehendes Live-Gespräch über ElevenLabs. Braucht Internet.
    case online

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prepared: "Vorbereitete Antworten"
        case .localModel: "Lokales Modell"
        case .online: "Online (ElevenLabs)"
        }
    }

    var detail: String {
        switch self {
        case .prepared: "Offline. Feste, geprüfte Sätze mit der Stimme des iPhones."
        case .localModel: "Offline. Lumi formuliert selbst, mit der Stimme des iPhones."
        case .online: "Stimme geht ins Internet. Nur Erwachsene, nur erfundene Dialoge."
        }
    }

    var systemImage: String {
        switch self {
        case .prepared: "text.book.closed.fill"
        case .localModel: "iphone"
        case .online: "wifi"
        }
    }

    var isOffline: Bool { self != .online }
}

/// Merkt sich die gewählte Gesprächsart. „Online“ wird absichtlich nie gespeichert:
/// Nach jedem Neustart der App ist wieder ein Offline-Modus aktiv.
@MainActor
@Observable
final class TalkModeStore {
    static let shared = TalkModeStore()

    static let modeKey = "lumi.talkMode"
    static let modelKey = "lumi.localModel"
    static let phrasesKey = "lumi.showsTestPhrases"
    static let knowledgeKey = "lumi.verbatimKnowledge"

    private(set) var mode: TalkMode
    private(set) var modelID: LocalModelID
    /// Blendet im Gespräch eine Leiste mit den festen Vergleichssätzen ein.
    var showsTestPhrases: Bool {
        didSet { defaults.set(showsTestPhrases, forKey: Self.phrasesKey) }
    }

    /// Geprüftes Wissen wörtlich sagen statt vom Modell umformulieren zu lassen. Sicherer, aber weniger Vergleich.
    var usesVerbatimKnowledge: Bool {
        didSet { defaults.set(usesVerbatimKnowledge, forKey: Self.knowledgeKey) }
    }

    /// Wird bei jedem Wechsel aufgerufen, damit nichts aus dem alten Modus weiterläuft.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.string(forKey: Self.modeKey).flatMap(TalkMode.init(rawValue:)) ?? .prepared
        mode = stored.isOffline ? stored : .prepared
        modelID = defaults.string(forKey: Self.modelKey).flatMap(LocalModelID.init(rawValue:)) ?? LocalModelCatalog.recommended
        showsTestPhrases = defaults.bool(forKey: Self.phrasesKey)
        usesVerbatimKnowledge = defaults.bool(forKey: Self.knowledgeKey)
    }

    func select(_ newMode: TalkMode) {
        guard newMode != mode else { return }
        mode = newMode
        if newMode.isOffline {
            defaults.set(newMode.rawValue, forKey: Self.modeKey)
        }
        onChange?()
    }

    func select(model: LocalModelID) {
        guard model != modelID else { return }
        modelID = model
        defaults.set(model.rawValue, forKey: Self.modelKey)
        onChange?()
    }
}
