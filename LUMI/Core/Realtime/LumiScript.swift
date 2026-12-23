import CryptoKit
import Foundation

/// Lumis Drehbuch für offline: alle Sätze, die sie sagen kann. Zu jedem gibt es eine Aufnahme mit ihrer
/// Originalstimme (`lumi_<Prüfsumme>.m4a`, erzeugt von tools/lumi-stimme). Neue Sätze kommen in `lumi_stimme.json`.
struct LumiScript: Decodable, Sendable {
    struct Topic: Decodable, Sendable, Equatable {
        let id: String
        /// Wörter, die das Thema auslösen (klein, ohne Umlautpunkte)
        let worte: [String]
        /// Mindestens eins davon muss zusätzlich vorkommen
        let mit: [String]?
        /// Wert von `LumiBehavior`, den Lumi dazu zeigt
        let verhalten: String?
        let antworten: [String]
    }

    struct Riddle: Decodable, Sendable, Equatable {
        let id: String
        let frage: String
        let richtige: [String]
        let tipp: String
        let richtig: String
        let loesung: String
        let auswahl: [String]
    }

    struct FairyTale: Decodable, Sendable {
        let dinge: [String]
        let anfang: String
        let teile: [String]
        let ende: String
        let fehlt: String
    }

    struct Telescope: Decodable, Sendable {
        let tiere: [String]
        let satz: String
    }

    /// Feste Situationen; jede hat eine oder mehrere Fassungen.
    enum Line: String, CaseIterable, Sendable {
        case greeting = "begruessung"
        case alreadyThere = "schon_da", cannotFly = "flug_geht_nicht"
        case pain = "schmerz", danger = "gefahr", greatFear = "grosse_angst"
        case fearAtHome = "angst_zuhause", fearAway = "angst_unterwegs", offerDeclined = "angebot_nein"
        case goodnight = "gute_nacht", stop = "aufhoeren", timeUp = "zeit_um"
        case lightOn = "licht_an", lightOff = "licht_aus", move = "bewegung", story = "geschichte"
        case madeUp = "ausgedacht", dislike = "mag_nicht", nothing = "nichts_tun"
        case unknownQuestion = "frage_unbekannt", praiseIdea = "idee_gelobt", tellMore = "erzaehl_weiter"
        case suggestion = "vorschlag", notUnderstood = "nicht_verstanden", dontKnow = "weiss_nicht"
        case justYes = "ja_allein", justNo = "nein_allein"
        case tickle = "kitzeln", stroke = "streicheln", window = "fenster"
        case cloud = "wolke", allClouds = "wolken_alle", leafFrog = "blatt_frosch", leafDrop = "blatt_tropfen"
        case joke = "witz", song = "lied", counting = "zaehlen", anotherRiddle = "raetsel_wiederholen_ende"
    }

    let zeilen: [String: [String]]
    let themen: [Topic]
    let raetsel: [String: [Riddle]]
    let maerchen: FairyTale
    let fernrohr: Telescope

    static let fileName = "lumi_stimme"

    /// Teil des App-Bundles und durch Tests abgesichert; ohne die Datei gäbe es keine Offline-Lumi.
    static let bundled: LumiScript = {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: "json") else {
            preconditionFailure("lumi_stimme.json fehlt im Bundle")
        }
        do {
            return try JSONDecoder().decode(LumiScript.self, from: Data(contentsOf: url))
        } catch {
            preconditionFailure("lumi_stimme.json ist nicht lesbar: \(error)")
        }
    }()

    // MARK: - Sätze

    func variants(_ line: Line) -> [String] { zeilen[line.rawValue] ?? [] }
    func arrival(at place: LumiPlace) -> String { zeilen["ankunft_\(place.rawValue)"]?.first ?? "" }
    func departure(to place: LumiPlace) -> String { zeilen["flug_\(place.rawValue)"]?.first ?? "" }
    func telescope(_ animal: String) -> String { fernrohr.satz.replacingOccurrences(of: "{}", with: animal) }

    /// Kleine Sätze, in denen Lumi von sich erzählt (ohne Fragen, denn beim Start hört sie noch nicht zu)
    var aboutLumi: [String] {
        ["wohnen", "muetze", "alter", "was_machst", "eule"]
            .flatMap { id in themen.first { $0.id == id }?.antworten ?? [] }
            .filter { !$0.contains("?") }
    }

    /// Eine Fassung einer Situation, z. B. `geschenk_stern`
    func moment(_ id: String) -> String? { zeilen[id]?.randomElement() }

    func topicSentence(_ id: String) -> String? { themen.first { $0.id == id }?.antworten.first }

    /// Märchen aus drei gewählten Dingen, Satz für Satz.
    func fairyTale(with things: [String]) -> [String] {
        guard things.count == maerchen.teile.count, things.allSatisfy(maerchen.dinge.contains) else { return [maerchen.fehlt] }
        return [maerchen.anfang] + zip(maerchen.teile, things).map { $0.replacingOccurrences(of: "{}", with: $1) } + [maerchen.ende]
    }

    /// Alles, was Lumi offline sagen kann (gleiche Menge wie in tools/lumi-stimme/zeilen.py).
    var allSentences: [String] {
        zeilen.values.flatMap { $0 }
            + themen.flatMap(\.antworten)
            + raetsel.values.flatMap { $0 }.flatMap { [$0.frage, $0.tipp, $0.richtig, $0.loesung] }
            + [maerchen.anfang, maerchen.ende, maerchen.fehlt]
            + maerchen.teile.flatMap { part in maerchen.dinge.map { part.replacingOccurrences(of: "{}", with: $0) } }
            + fernrohr.tiere.map(telescope)
    }

    // MARK: - Aufnahmen

    static func recordingName(for sentence: String) -> String {
        let digest = SHA256.hash(data: Data(sentence.utf8)).map { String(format: "%02x", $0) }.joined()
        return "lumi_" + digest.prefix(16)
    }

    static func recording(for sentence: String, in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: recordingName(for: sentence), withExtension: "m4a")
    }
}
