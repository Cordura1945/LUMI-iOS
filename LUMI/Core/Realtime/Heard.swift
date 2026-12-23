import Foundation

/// Etwas, das Lumi gleich tun soll. Kinder sagen das selten als Befehl, sondern fragen
/// („Kannst du mal hüpfen?“), umschreiben es oder sprechen es verwaschen aus.
enum ChildWish: Equatable {
    case travel(LumiPlace)
    /// „Können wir irgendwo hinfliegen?“: Das Ziel sucht Lumi aus.
    case travelAnywhere
    case lantern(on: Bool)
    case move(LumiMove)
}

/// Eine Äußerung des Kindes, vereinfacht (klein, ohne Umlautpunkte).
struct Heard {
    let text: String
    let words: [String]
    /// Wie `words`, aber ohne Füllwörter am Anfang („Du Lumi, kannst du …“ → „kannst du …“)
    private let core: [String]
    private let wordSet: Set<String>
    private let joined: String
    private let compact: String

    init(_ utterance: String) {
        text = LumiReplyGuard.fold(utterance)
        words = text.split { !$0.isLetter }.map(String.init)
        core = Array(words.drop { Self.fillers.contains($0) })
        wordSet = Set(words)
        joined = words.joined(separator: " ")
        compact = words.joined()
    }

    private static let fillers: Set<String> = [
        "lumi", "du", "und", "ah", "ahm", "hm", "ja", "aber", "hey", "hallo", "okay", "ok", "bitte", "sag", "mal", "dann", "jetzt", "also", "oh", "na"
    ]

    // MARK: - Wörter

    func has(_ values: String...) -> Bool { values.contains(where: wordSet.contains) }
    func contains(_ phrase: String) -> Bool { joined.contains(phrase) }
    func hasStem(_ stems: String...) -> Bool { hasStem(stems) }
    func hasStem(_ stems: [String]) -> Bool {
        words.contains { word in stems.contains { stem in stem.count <= 2 ? word == stem : word.hasPrefix(stem) } }
    }

    /// Ganzes Wort, bei längeren Wörtern auch als Anfang („Schneemänner“ → „schnee“)
    func hasWord(_ value: String) -> Bool {
        words.contains { matches($0, value) }
    }

    func matches(_ word: String, _ value: String) -> Bool {
        word == value || (value.count >= 5 && word.hasPrefix(value))
    }

    private func startsWith(_ values: String...) -> Bool { core.first.map(values.contains) ?? false }

    // MARK: - Art der Äußerung

    /// Der Satz bricht hörbar ab: Das Kind denkt noch nach.
    var soundsUnfinished: Bool {
        guard let last = words.last else { return true }
        if ["und", "oder", "aber", "weil", "dass", "wenn", "dann", "der", "die", "das", "den", "dem", "ein", "eine", "einen",
            "mein", "meine", "meinen", "dein", "deine", "ich", "im", "in", "ins", "zu", "zum", "zur", "nach", "mit", "ah", "ahm", "hm", "also", "von", "fur",
            "kannst", "konnen", "wollen", "willst"].contains(last) { return true }
        return ["kannst du", "kannst du mal", "konnen wir", "wollen wir", "willst du", "magst du", "darf ich", "lass uns"].contains(joined)
    }

    var isNegated: Bool { has("nicht", "kein", "keine", "keinen", "nie", "niemals") }

    /// Verneint und auch so gemeint. „Können wir nicht mal wegfliegen?“ ist dagegen ein Wunsch.
    private var isRefused: Bool {
        guard isNegated else { return false }
        let isPoliteRequest = asksForSomething && !has("kein", "keine", "keinen", "nie", "niemals") && !contains("nicht mehr") && !contains("bitte nicht")
        return !isPoliteRequest
    }

    var isQuestion: Bool {
        guard let first = words.first else { return false }
        return Self.questionWords.contains(first) || ["wohin", "kannst", "konnen", "darf"].contains(first) || asksForInformation || asksForSomething
    }

    private static let questionWords: Set<String> = [
        "was", "wer", "wie", "wo", "warum", "wieso", "weshalb", "wann", "woher", "welche", "welcher", "welches", "gibt", "ist", "sind", "hast", "bist"
    ]

    /// Das Kind möchte etwas wissen, nicht dass etwas passiert.
    var asksForInformation: Bool { core.first.map(Self.questionWords.contains) ?? false }

    /// „Kannst du …“, „Können wir …“: als Frage gesprochen, aber eine Bitte
    var asksForSomething: Bool {
        startsWith("kannst", "konntest", "willst", "magst", "mochtest", "wollen", "darf", "durfen", "lass", "komm")
            || (startsWith("konnen", "konnten", "kann", "sollen") && has("wir", "du", "ich", "uns", "lumi"))
    }

    var isYes: Bool { !isNegated && words.count <= 5 && has("ja", "jaa", "jaaa", "jo", "gerne", "gern", "okay", "ok", "klar", "bitte", "au", "genau", "joa", "jep") }
    var startsWithYes: Bool { !isNegated && ["ja", "jaa", "jaaa", "jo", "au", "okay", "ok", "klar", "gerne", "gern", "joa", "jep"].contains(words.first ?? "") }
    var isNo: Bool { words.count <= 5 && has("nein", "ne", "nee", "no", "nicht", "lieber") && destination == nil }

    /// Erzählt von früher oder von jemand anderem („Der Frosch hüpft“, „Gestern sind wir geflogen“)
    private var isTold: Bool {
        if has("war", "waren", "hatte", "hatten", "gestern", "gewesen") { return true }
        if has("hat", "haben", "habe", "hab"), !has("lust") { return true }
        let isAboutOthers = startsWith("der", "die", "das", "ein", "eine", "mein", "meine", "unser", "unsere", "er", "sie", "es", "man", "mama", "papa", "oma", "opa")
        return isAboutOthers && !has("du", "wir", "uns", "lumi", "kannst", "bitte", "soll")
    }

    private var speaksToLumi: Bool {
        asksForSomething || has("du", "dich", "wir", "uns", "lumi", "mal", "bitte", "komm", "lass", "kannst", "will", "mochte", "mochten", "wollen", "lust", "noch", "nochmal")
    }

    // MARK: - Wünsche

    var wish: ChildWish? {
        guard !words.isEmpty else { return nil }
        if let on = lanternWish { return .lantern(on: on) }
        guard !isRefused, !isTold else { return nil }
        return travelWish ?? moveWish.map(ChildWish.move)
    }

    // MARK: Laterne

    private var lanternWish: Bool? {
        // „Hör auf zu leuchten“, „nicht mehr leuchten“
        if hasStem("leucht"), contains("nicht mehr leucht") || contains("hor auf") { return false }
        guard !isRefused, !asksForInformation, !contains("ist aus"), !contains("ist an") else { return nil }
        if has("hat", "haben", "habe", "war") { return nil }

        let namesLantern = hasStem("licht", "latern", "lampe", "lampchen") || has("lich", "lischt", "lampi") || isClose(to: ["laterne"], within: 1)
        let off = has("aus") || hasStem("ausmach", "ausschalt", "ausknips", "ausgeh", "ausstell", "ausdreh", "ausloschen", "losch")
        let on = has("an") || hasStem("anmach", "anschalt", "einschalt", "anknips", "angeh", "anstell", "anzund")
        let makes = has("mach", "mache", "machst", "machen")

        if namesLantern {
            if off { return false }
            if on { return true }
            if has("dunkel", "dunkler") { return !makes }
            if has("hell", "heller") { return !contains("zu hell") }
            if hasStem("leucht") { return true }
            return nil
        }
        if hasStem("leucht"), speaksToLumi || words.count <= 2 { return true }
        guard makes, words.count <= 5 else { return nil }
        if has("dunkel", "dunkler") { return false }
        if has("hell", "heller") { return true }
        guard words.count <= 3 else { return nil }
        if off { return false }
        return has("an") ? true : nil
    }

    // MARK: Reisen

    /// Ein Ort, den Lumi kennt, auch in Kinderworten („Märchenwelt“, „Flüster Wald“, „zu den Wolken“)
    var destination: LumiPlace? { namedPlace ?? hintedPlace }

    /// Der Name selbst, auch leicht verhört („Düsterwald“, „Merchendorf“)
    var namedPlace: LumiPlace? {
        if compact.contains("geheim"), hasStem("baumhaus", "haus", "versteck") || compact.contains("baumhaus") { return .geheimesBaumhaus }
        if compact.contains("flusterw") { return .fluesterwald }
        for ending in ["dorf", "welt", "land", "wald", "stadt", "reich"] where compact.contains("marchen" + ending) { return .maerchendorf }
        for ending in ["land", "welt", "reich"] where compact.contains("wolken" + ending) { return .wolkenland }
        if isClose(to: ["marchendorf", "marchenwelt", "marchenland"], within: 2) { return .maerchendorf }
        if isClose(to: ["flusterwald"], within: 2) { return .fluesterwald }
        if isClose(to: ["wolkenland"], within: 2) { return .wolkenland }
        if compact.contains("baumhaus") || contains("nach hause") { return .baumhaus }
        return nil
    }

    /// Nur ein Hinweis; zählt nur, wenn das Kind auch dorthin will.
    private var hintedPlace: LumiPlace? {
        if has("marchen") { return .maerchendorf }
        if words.contains(where: { $0.hasSuffix("wald") || $0 == "walde" }) { return .fluesterwald }
        if has("wolke", "wolken", "himmel") { return .wolkenland }
        if has("fernrohr", "geheime", "geheimes", "geheimen") { return .geheimesBaumhaus }
        if has("zuhause", "hause", "heim", "zuruck") { return .baumhaus }
        return nil
    }

    private var flies: Bool {
        words.contains { word in ["flieg", "wegflieg", "losflieg", "hinflieg", "mitflieg", "abflieg", "rumflieg", "verreis"].contains { word.hasPrefix($0) } }
            || has("reisen", "reise", "besuchen", "besuch", "ausflug")
    }

    /// Fragen, die trotzdem „Los!“ bedeuten: „Wie kommen wir ins Wolkenland?“, „Wo fliegen wir hin?“
    private var asksHowToGetThere: Bool {
        has("wir", "uns", "ich") && (startsWith("wie") && hasStem("komm", "flieg") || startsWith("wo") && has("hin") || startsWith("wann") && flies)
    }

    private var travelWish: ChildWish? {
        guard !asksForInformation || asksHowToGetThere else { return nil }
        // Ausflüge der Familie sind keine Reise mit Lumi.
        let isFamilyPlan = hasStem("urlaub", "flugzeug", "flughafen")
            || (!hasStem("flieg") && !asksForSomething && has("mama", "papa", "oma", "opa", "morgen", "kita", "kindergarten", "schule"))
        let wantsToGo = asksForSomething || has(
            "gehen", "gehn", "geh", "los", "komm", "kommen", "bring", "lass", "hin", "rein", "will", "wollen", "mochte", "mochten", "bitte", "zeig", "ab", "auf"
        )

        if let place = namedPlace {
            guard !isFamilyPlan || flies else { return nil }
            return flies || wantsToGo || asksHowToGetThere || words.count <= 3 ? .travel(place) : nil
        }
        guard !isFamilyPlan else { return nil }
        if let place = hintedPlace {
            let hasDirection = has("in", "ins", "zu", "zum", "zur", "nach", "hoch", "rauf", "durch", "durchs", "heim", "zuruck")
            if hasDirection, flies || wantsToGo || asksHowToGetThere || (words.count <= 3 && place != .baumhaus) { return .travel(place) }
        }

        let isCommand = core.first?.hasPrefix("flieg") ?? false
        guard speaksToLumi || asksHowToGetThere || isCommand || words.count <= 3 else { return nil }
        let anywhere = has("irgendwo", "irgendwohin", "irgendwohinfliegen", "woanders", "woandershin", "wohin", "weg", "hin", "raus", "abenteuer", "ausflug", "reise")
        if flies {
            let together = has("wir", "uns", "mir", "mich", "zusammen", "mit", "los", "will", "mochte", "lust")
            let leaves = hasStem("wegflieg", "losflieg", "hinflieg", "mitflieg", "verreis") || has("reisen")
            if anywhere || leaves || words == ["fliegen"] || (together && !contains("zu mir")) { return .travelAnywhere }
        } else if anywhere, wantsToGo, !has("weg", "hin") || contains("weg hier") || contains("weg von hier") || contains("wo hin") || contains("anders hin") || contains("irgendwo hin") {
            return .travelAnywhere
        } else if contains("nimm mich mit") || contains("mich mitnehmen") {
            return .travelAnywhere
        }
        return nil
    }

    // MARK: Bewegungen

    private var moveWish: LumiMove? {
        // „Wie hoch kannst du hüpfen?“ zeigt Lumi einfach, „Warum hüpfen Frösche?“ ist eine Frage.
        guard !asksForInformation || (startsWith("wie") && has("du")) else { return nil }
        guard let (move, stems) = namedMove else { return nil }
        let isCommand = core.first.map { first in stems.contains { first.hasPrefix($0) } } ?? false
        // „Ich kann schon hüpfen“ erzählt das Kind von sich.
        if has("ich"), !has("du", "dich", "dass", "will", "mochte", "wir") { return nil }
        return isCommand || speaksToLumi || words.count <= 2 ? move : nil
    }

    /// Bewegung und die Wortanfänge, an denen Lumi sie erkennt
    private var namedMove: (LumiMove, [String])? {
        let fly = ["flieg", "schweb"]
        if hasStem("rundflug", "looping") || (hasStem(fly) && (contains("im kreis") || has("runde", "runden"))) { return (.rundflug, fly + ["rundflug", "looping"]) }
        let turn = ["dreh", "pirouette", "tanz"]
        if hasStem(turn) || contains("im kreis") { return (.drehen, turn) }
        let hop = ["hupf", "hups", "hupp", "hops", "hopp", "spring", "sprung"]
        if hasStem(hop) || has("hupen", "hufen") { return (.huepfen, hop + ["hupen", "hufen"]) }
        if hasStem("wink") { return (.winken, ["wink"]) }
        if hasStem("flatter") || (hasStem("flugel") && hasStem("schlag", "beweg", "wackel", "zeig")) { return (.fluegel_schlagen, ["flatter", "schlag", "beweg", "zeig"]) }
        if has("nick", "nicke", "nicken", "nickst") { return (.nicken, ["nick"]) }
        if has("kopf"), hasStem("schuttel") { return (.kopf_schuetteln, ["schuttel"]) }
        if hasStem("blinz", "zwinker") { return (.blinzeln, ["blinz", "zwinker"]) }
        if has("kuschel", "kuscheln", "kuschelst", "knuddel", "knuddeln", "umarm", "umarmen", "umarmst") { return (.kuscheln, ["kuschel", "knuddel", "umarm"]) }
        if hasStem(fly) { return (.fliegen, fly) }
        return nil
    }

    // MARK: - Ähnlich klingende Wörter

    /// Ein Wort (oder zwei getrennt verstandene) weicht höchstens um so viele Buchstaben ab.
    private func isClose(to names: [String], within limit: Int) -> Bool {
        let pairs = zip(words, words.dropFirst()).map { $0 + $1 }
        return (words + pairs).contains { candidate in
            names.contains { name in
                abs(candidate.count - name.count) <= limit && candidate.count >= 6 && Self.distance(candidate, name) <= limit
            }
        }
    }

    /// Anzahl geänderter, fehlender oder zusätzlicher Buchstaben
    static func distance(_ first: String, _ second: String) -> Int {
        let a = Array(first), b = Array(second)
        guard !a.isEmpty else { return b.count }
        guard !b.isEmpty else { return a.count }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var diagonal = row[0]
            row[0] = i
            for j in 1...b.count {
                let previous = row[j]
                row[j] = min(row[j] + 1, row[j - 1] + 1, diagonal + (a[i - 1] == b[j - 1] ? 0 : 1))
                diagonal = previous
            }
        }
        return row[b.count]
    }
}
