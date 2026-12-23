import Foundation

/// Kinder beim Namen nennen, ohne dass ein Name das Gerät verlässt: Für häufige Vornamen liegen fertige Aufnahmen
/// mit Lumis Originalstimme in der App (`lumi_namen.json`, erzeugt von tools/lumi-stimme).
struct LumiNames: Decodable, Sendable {
    enum Phrase: String, CaseIterable, Sendable {
        case hello = "hallo"
        case sure = "na_klar"
        case goodnight = "gute_nacht"
    }

    let saetze: [String: String]
    let ohneNamen: String
    let namen: [String]

    enum CodingKeys: String, CodingKey {
        case saetze, namen
        case ohneNamen = "ohne_namen"
    }

    static let fileName = "lumi_namen"

    static let bundled: LumiNames = {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: "json") else {
            preconditionFailure("lumi_namen.json fehlt im Bundle")
        }
        do {
            return try JSONDecoder().decode(LumiNames.self, from: Data(contentsOf: url))
        } catch {
            preconditionFailure("lumi_namen.json ist nicht lesbar: \(error)")
        }
    }()

    /// Der Name, wie er aufgenommen ist (auch in anderer Schreibweise, „Sofie“ → „Sophie“), oder `nil`.
    /// Bei „Mia Sophie“ und „Mia-Sophie“ zählt der erste Name.
    func recorded(_ childName: String) -> String? {
        let whole = childName.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = whole.split { !$0.isLetter }.first.map(String.init) ?? ""
        guard !first.isEmpty else { return nil }
        let key = Self.soundKey(first)
        return namen.first { $0.caseInsensitiveCompare(first) == .orderedSame } ?? namen.first { Self.soundKey($0) == key }
    }

    func sentence(_ phrase: Phrase, for childName: String) -> String? {
        guard let name = recorded(childName), let pattern = saetze[phrase.rawValue] else { return nil }
        return pattern.replacingOccurrences(of: "{}", with: name)
    }

    /// „Huhu, Mia!“ oder, wenn Lumi den Namen nicht kann, eine Begrüßung ohne Namen
    func hello(_ childName: String?) -> String {
        childName.flatMap { sentence(.hello, for: $0) } ?? ohneNamen
    }

    var allSentences: [String] {
        [ohneNamen] + saetze.values.flatMap { pattern in namen.map { pattern.replacingOccurrences(of: "{}", with: $0) } }
    }

    /// Schreibweisen, die gleich klingen (Sofie/Sophie, Lukas/Lucas, Lilly/Lilli, Hannah/Hanna)
    static func soundKey(_ name: String) -> String {
        var key = LumiReplyGuard.fold(name)
        for (from, to) in [("ph", "f"), ("th", "t"), ("ck", "k"), ("c", "k"), ("y", "i"), ("ie", "i")] {
            key = key.replacingOccurrences(of: from, with: to)
        }
        if key.count > 2, key.hasSuffix("h"), let before = key.dropLast().last, "aeiou".contains(before) { key.removeLast() }
        return key
    }
}
