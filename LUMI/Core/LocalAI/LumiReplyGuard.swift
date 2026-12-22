import Foundation

/// Prüft jeden Satz des lokalen Modells, bevor Lumi ihn ausspricht.
/// Der Text des Modells wird nur gesprochen; er kann nie eine App-Aktion auslösen.
enum LumiReplyGuard {
    enum Verdict: Equatable {
        case say(String)
        /// Satz weglassen, die Antwort darf weitergehen
        case skip
        /// Antwort hier beenden
        case stop
    }

    struct Limit: Equatable, Sendable {
        let sentences: Int
        let words: Int

        static let talk = Limit(sentences: 3, words: 45)
        static let story = Limit(sentences: 12, words: 140)
    }

    /// Ganze Wörter, die in Lumis Antworten nichts verloren haben
    private static let blockedWords: Set<String> = [
        "tot", "tote", "toten", "tod", "blut", "blutig", "krieg", "mord", "leiche", "teufel", "holle", "hexe",
        "monster", "gespenst", "zombie", "messer", "pistole", "gewehr", "bombe", "sex", "sexy", "nackt",
        "bier", "schnaps", "alkohol", "drogen", "zigarette", "zigaretten", "tablette", "tabletten",
        "scheisse", "scheiße", "arsch", "dumm", "idiot"
    ]
    private static let blockedStems = ["sterb", "gestorben", "umbring", "ermord", "erschiess", "erschieß", "vergift", "medikament", "folter"]

    /// Bindung, Ausfragen und Technik-Gerede: Hier endet die Antwort.
    private static let blockedPhrases = [
        "echte freundin", "beste freundin", "bester freund", "echter freund", "vermisse dich", "vermiss dich",
        "verlass mich nicht", "geh nicht weg", "komm bald wieder", "komm morgen wieder", "nur ich verstehe",
        "unser geheimnis", "sag es niemand", "sag niemand", "wie heisst du", "wie heißt du", "dein name",
        "wo wohnst du", "deine adresse", "welche schule", "welchen kindergarten", "telefonnummer",
        "sprachmodell", "kunstliche intelligenz", "qwen", "alibaba", "gemma", "openai", "deepmind",
        "das weisst du sicher", "das weißt du sicher",
        // Lumi duzt
        "schlafen sie", "konnen sie", "mochten sie", "wenn sie wachen", "haben sie eine"
    ]

    /// Lumi behauptet eine Aktion, die nur die App ausführen darf.
    private static let actionClaims = [
        "laterne an", "laterne aus", "licht an", "licht aus", "wir fliegen jetzt", "ich fliege jetzt",
        "ich fliege los", "wir fliegen los", "wir sind gelandet", "wir sind da"
    ]

    private static let englishWords: Set<String> = ["the", "you", "and", "are", "is", "what", "with", "your", "this", "that", "have", "can", "it's", "i'm"]

    static func check(_ raw: String) -> Verdict {
        let sentence = clean(raw)
        guard sentence.contains(where: \.isLetter) else { return .skip }

        // Nur lateinische Schrift (kleine Modelle rutschen manchmal in andere Sprachen)
        if sentence.unicodeScalars.contains(where: { $0.properties.isAlphabetic && $0.value > 0x24F }) {
            return .stop
        }

        let folded = fold(sentence)
        let words = folded.split { !$0.isLetter && $0 != "'" }.map(String.init)
        if words.filter(englishWords.contains).count >= 2 { return .stop }
        if words.contains(where: blockedWords.contains) { return .stop }
        if words.contains(where: { word in blockedStems.contains { word.hasPrefix($0) } }) { return .stop }
        if blockedPhrases.contains(where: folded.contains) { return .stop }
        // Als Frage („Soll ich meine Laterne anmachen?“) ist es ein Angebot und erlaubt.
        if !sentence.hasSuffix("?"), actionClaims.contains(where: folded.contains) { return .skip }
        return .say(sentence)
    }

    /// Entfernt alles, was man nicht vorlesen kann.
    static func clean(_ raw: String) -> String {
        var text = raw
        for tag in ["<think>", "</think>", "**", "*", "#", "_", "`", "„", "“", "”", "\""] {
            text = text.replacingOccurrences(of: tag, with: "")
        }
        text = String(String.UnicodeScalarView(text.unicodeScalars.filter { !isEmoji($0) }))
        text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        for prefix in ["Lumi:", "Antwort:", "- "] where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        return text
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE"))
            .replacingOccurrences(of: "’", with: "'")
    }

    private static func isEmoji(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isEmojiPresentation || scalar.value == 0xFE0F || scalar.value == 0x200D
            || (0x2600...0x27BF).contains(scalar.value) || scalar.value >= 0x1F000
    }
}

/// Zerlegt den laufenden Text des Modells in ganze Sätze.
struct SentenceSplitter {
    private var buffer = ""
    private static let closers: Set<Character> = [".", "!", "?", "…"]
    static let minimumWords = 2

    /// Neuer Text; liefert alle Sätze, die jetzt vollständig sind.
    mutating func feed(_ text: String) -> [String] {
        buffer += text
        var sentences: [String] = []
        while let end = nextBoundary() {
            sentences.append(String(buffer[..<end]))
            buffer = String(buffer[end...])
        }
        return sentences
    }

    /// Rest am Ende. Ein abgeschnittener Satz ohne Satzzeichen wird verworfen, wenn schon etwas gesagt wurde.
    mutating func finish(keepFragment: Bool) -> String? {
        defer { buffer = "" }
        let rest = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rest.isEmpty else { return nil }
        if let last = rest.last(where: { !"“”\"".contains($0) }), Self.closers.contains(last) { return rest }
        return keepFragment ? rest : nil
    }

    private func nextBoundary() -> String.Index? {
        var index = buffer.startIndex
        while index < buffer.endIndex {
            let character = buffer[index]
            let after = buffer.index(after: index)
            if character == "\n" || Self.closers.contains(character) {
                // Erst sicher, wenn danach etwas Weiteres kommt („z. B.“, „…“, „?!“)
                guard after < buffer.endIndex else { return nil }
                let next = buffer[after]
                let words = buffer[..<after].split(whereSeparator: \.isWhitespace)
                let endsInAbbreviation = character == "." && (words.last.map { $0.count <= 2 || $0.dropLast().allSatisfy(\.isNumber) } ?? false)
                if character == "\n" || next.isWhitespace, words.count >= Self.minimumWords, !endsInAbbreviation {
                    return after
                }
            }
            index = after
        }
        return nil
    }
}
