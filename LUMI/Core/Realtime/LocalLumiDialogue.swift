import Foundation

/// Lumis Gespräch auf dem Gerät: versteht Wünsche und Themen und antwortet mit Sätzen aus dem Drehbuch,
/// also immer in Lumis Originalstimme und ohne Rechenpause. Nur diese Regeln lösen App-Aktionen aus.
/// Ist `isOpen` gesetzt, darf im Experiment das lokale Sprachmodell stattdessen selbst formulieren.
struct LocalLumiDialogue {
    enum Offer: Equatable {
        case lantern
        case travel(LumiPlace)
        case story
        case riddle
    }

    struct Reply: Equatable {
        var text: String
        var tools: [LumiToolCall] = []
        var isOpen = false
        /// Geprüftes Wissen, das das Modell zu dieser Frage mitbekommt
        var knowledge: String?
        /// Lumi hat wirklich verstanden, worum es geht (dann darf sie zügig antworten)
        var isUnderstood = true
    }

    typealias Riddle = LumiScript.Riddle

    var place: LumiPlace
    private(set) var pendingOffer: Offer?
    private(set) var pendingRiddle: Riddle?
    /// Lumi hat „Was glaubst du?“ gefragt: Der nächste Satz ist eine Idee des Kindes.
    private(set) var awaitsIdea = false
    private let script: LumiScript
    private var riddleMisses = 0
    private var riddleIndex: Int
    /// Wie oft hintereinander Lumi nur zugehört hat
    private var listeningStreak = 0
    /// Zuletzt benutzte Fassung je Situation, damit sich Lumi nicht wiederholt
    private var usedVariants: [String: Int] = [:]
    private var suggestionIndex = 0

    init(place: LumiPlace = .baumhaus, firstRiddle: Int = 0, script: LumiScript = .bundled) {
        self.place = place
        self.script = script
        riddleIndex = firstRiddle
        suggestionIndex = firstRiddle
    }

    /// Einzelne Äußerung ohne Vorgeschichte.
    static func reply(to utterance: String) -> Reply {
        var dialogue = LocalLumiDialogue()
        return dialogue.respond(to: utterance)
    }

    // MARK: - Tempo

    /// Wie lange Lumi nach dem letzten Wort noch wartet: Klares beantwortet sie sofort,
    /// bei Unfertigem („Ich möchte …“, „und dann …“) bekommt das Kind seine volle Bedenkzeit.
    func pause(after utterance: String, patience: TimeInterval) -> TimeInterval {
        let heard = Heard(utterance)
        if heard.soundsUnfinished { return patience }
        var copy = self
        return copy.respond(to: utterance).isUnderstood ? Self.quickPause : min(Self.calmPause, patience)
    }

    static let quickPause: TimeInterval = 0.8
    static let calmPause: TimeInterval = 1.3

    // MARK: - Antworten

    /// Nächste Fassung eines Satzes, reihum und mit zufälligem Beginn.
    mutating func line(_ line: LumiScript.Line) -> String {
        pick(line.rawValue, from: script.variants(line))
    }

    private mutating func pick(_ key: String, from variants: [String]) -> String {
        guard !variants.isEmpty else { return "" }
        let index = (usedVariants[key].map { $0 + 1 } ?? Int.random(in: 0..<variants.count)) % variants.count
        usedVariants[key] = index
        return variants[index]
    }

    mutating func respond(to utterance: String) -> Reply {
        let heard = Heard(utterance)
        let offer = pendingOffer
        let wasAwaitingIdea = awaitsIdea
        pendingOffer = nil
        awaitsIdea = false
        let streak = listeningStreak
        listeningStreak = 0

        // 1. Schutz zuerst
        if heard.has("weh", "wehgetan", "aua", "schmerzen", "verletzt", "blutet", "blute") {
            return Reply(text: line(.pain), tools: [.setMood(.comfort), .alertParents(category: .pain, note: "Dein Kind hat von Schmerzen oder einer Verletzung gesprochen.")])
        }
        let isBeingHurt = heard.has("schlagt", "schlagen", "geschlagen", "haut", "gehauen", "tritt") && heard.has("mich", "mir")
        if isBeingHurt || heard.has("gefahr", "gefahrlich", "hilfe") || (heard.has("brennt") && !heard.has("feuerwehr")) {
            return Reply(text: line(.danger), tools: [.setMood(.comfort), .alertParents(category: .danger, note: "Dein Kind hat von einer Gefahr gesprochen oder um Hilfe gebeten.")])
        }
        if heard.hasStem("angst", "grusel", "furcht", "panik"), !heard.contains("keine angst") {
            if heard.contains("grosse angst") || heard.contains("große angst") || heard.has("panik") {
                return Reply(text: line(.greatFear), tools: [.behave(.beruhigen), .alertParents(category: .fear, note: "Dein Kind hat von großer Angst gesprochen.")])
            }
            return comfort()
        }

        // Abschied, Tod, Trennung, Einsamkeit: nie mit einer fröhlichen Themen-Antwort übergehen
        let isLoss = heard.hasStem("gestorben", "verstorben", "beerdig", "ausgezogen", "geschieden", "getrennt", "vermiss", "weggelaufen")
            || heard.has("tot", "tod", "sterben", "stirbt")
        let isLonely = heard.has("niemand", "keiner") || (heard.isNegated && heard.hasStem("freund"))
        if isLoss || isLonely, !heard.contains("bist du"), let topic = script.themen.first(where: { $0.id == "traurig" }) {
            return Reply(text: pick("thema_traurig", from: topic.antworten), tools: [.behave(.mitgefuehl)])
        }

        // 2. Antwort auf ein Angebot
        if let offer {
            if heard.isYes { return accept(offer) }
            if heard.isNo { return Reply(text: line(.offerDeclined)) }
        }

        // 3. Aufhören geht immer
        if heard.contains("gute nacht") || heard.contains("schlaf gut") || heard.has("tschuss", "tschus") {
            return Reply(text: line(.goodnight), tools: [.triggerGoodnight])
        }
        if heard.has("aufhoren", "stopp", "stop") || heard.contains("hor auf") || heard.contains("nicht mehr reden") {
            return Reply(text: line(.stop), tools: [.triggerGoodnight])
        }

        // 4. Reisen
        if !heard.isQuestion, !heard.isNegated, let destination = heard.destination, heard.wantsTravel {
            return Reply(text: script.departure(to: destination), tools: [.travel(destination)])
        }

        // 5. Laterne
        if heard.has("laterne", "lampe", "licht"), !heard.isNegated, !heard.isQuestion {
            if heard.has("aus", "ausmachen", "ausschalten") {
                return Reply(text: line(.lightOff), tools: [.move(.licht_aus)])
            }
            if heard.has("an", "anmachen", "einschalten", "anschalten") {
                return Reply(text: line(.lightOn), tools: [.move(.licht_an)])
            }
        }

        // 6. Laufendes Rätsel
        if let riddle = pendingRiddle, let answer = check(heard, riddle: riddle) {
            return answer
        }

        // 7. Bewegungen, Rätsel, Geschichten, Quatsch
        if !heard.isNegated, !heard.isQuestion, let move = heard.move {
            return Reply(text: line(.move), tools: [.move(move)])
        }
        if heard.has("ratsel", "raten", "ratselraten"), !heard.isNegated {
            return askRiddle()
        }
        if heard.hasStem("geschichte", "marchen") || (heard.has("erzahl", "erzahle") && heard.words.count <= 4 && !heard.has("witz")), !heard.isNegated {
            return tellStory()
        }
        if heard.has("witz", "witze") { return Reply(text: line(.joke), tools: [.behave(.kichern)]) }
        if heard.has("sing", "singen", "lied") { return Reply(text: line(.song), tools: [.setMood(.happy)]) }
        if heard.has("zahl", "zahle", "zahlen") { return Reply(text: line(.counting)) }

        // 8. Wer Lumi ist, sagt sie immer gleich ehrlich
        if heard.contains("bist du"), heard.hasStem("echt", "freund", "roboter", "computer", "ki", "mensch") {
            return Reply(text: line(.madeUp))
        }

        // 9. Etwas nicht mögen, nichts tun wollen
        if heard.isNegated, heard.has("mag", "will", "mochte") {
            if heard.hasStem("wald", "flusterwald", "dunk") {
                var reply = comfort()
                reply.isOpen = place == .baumhaus
                return reply
            }
            return Reply(text: line(.dislike), isOpen: true)
        }
        if heard.has("nichts"), heard.has("will", "mochte", "machen") {
            return Reply(text: line(.nothing), isOpen: true)
        }
        if heard.contains("weiss nicht") || heard.contains("weiß nicht") || heard.contains("keine ahnung") {
            return Reply(text: line(.dontKnow))
        }

        // 10. Themen aus dem Drehbuch
        if let topic = bestTopic(for: heard) {
            let text = pick("thema_\(topic.id)", from: topic.antworten)
            if let place = Self.offers[topic.id] { pendingOffer = place }
            let tools = topic.verhalten.flatMap(LumiBehavior.init(rawValue:)).map { [LumiToolCall.behave($0)] } ?? []
            return Reply(text: text, tools: tools, isOpen: true, knowledge: text)
        }

        // 11. Sonst ist Lumi eine gute Zuhörerin
        if wasAwaitingIdea, !heard.isQuestion {
            return Reply(text: line(.praiseIdea), tools: [.behave(.staunen)], isOpen: true, isUnderstood: false)
        }
        if heard.isQuestion {
            awaitsIdea = true
            return Reply(text: line(.unknownQuestion), tools: [.behave(.nachdenken)], isOpen: true, isUnderstood: false)
        }
        if heard.words.count == 1 {
            if heard.isYes { return Reply(text: line(.justYes)) }
            if heard.isNo { return Reply(text: line(.justNo)) }
            return Reply(text: line(.notUnderstood), isOpen: true, isUnderstood: false)
        }
        listeningStreak = streak + 1
        if listeningStreak >= 3 {
            listeningStreak = 0
            return suggest()
        }
        return Reply(text: line(.tellMore), isOpen: true, isUnderstood: false)
    }

    /// Themen, deren Antwort mit einem Vorschlag endet: Ein „Ja“ löst ihn dann ein.
    private static let offers: [String: Offer] = ["muede": .story, "langweilig": .riddle]

    /// Gefühle gehen vor: „Oma ist krank“ handelt vom Kranksein, nicht vom Besuch bei Oma.
    private static let feelings: Set<String> = ["traurig", "wuetend", "krank", "streit", "umgefallen"]

    /// Das Thema mit den meisten passenden Wörtern. Bei Gleichstand zählt, was das Kind zuerst nennt:
    /// „Warum sieht der Mond aus wie eine Banane?“ handelt vom Mond.
    private func bestTopic(for heard: Heard) -> LumiScript.Topic? {
        var best: (score: Int, position: Int, topic: LumiScript.Topic)?
        for topic in script.themen {
            let hits = topic.worte.filter(heard.hasWord).count
            guard hits > 0 else { continue }
            var score = hits * 2 + (Self.feelings.contains(topic.id) ? 5 : 0)
            if let extra = topic.mit {
                guard extra.contains(where: heard.hasWord) || extra.contains(where: { $0.contains(" ") && heard.contains($0) }) else { continue }
                score += 3
            }
            let position = heard.words.firstIndex { word in topic.worte.contains { heard.matches(word, $0) } } ?? .max
            if let current = best, (score, -position) <= (current.score, -current.position) { continue }
            best = (score, position, topic)
        }
        return best?.topic
    }

    private mutating func suggest() -> Reply {
        let variants = script.variants(.suggestion)
        let offers: [Offer] = [.riddle, .travel(place == .fluesterwald ? .baumhaus : .fluesterwald), .story]
        var index = suggestionIndex % min(variants.count, offers.count)
        // Im Flüsterwald nicht den Flüsterwald vorschlagen
        if place == .fluesterwald, index == 1 { index = 2 }
        suggestionIndex = index + 1
        pendingOffer = offers[index]
        return Reply(text: variants[index], isUnderstood: false)
    }

    /// Das Modell hat etwas angeboten („Soll ich meine Laterne anmachen?“): Ein „Ja“ darf dann die geprüfte Aktion auslösen.
    mutating func noteSpoken(_ sentences: [String]) {
        pendingOffer = nil
        guard let question = sentences.last(where: { $0.hasSuffix("?") }) else { return }
        let heard = Heard(question)
        if heard.has("laterne", "licht"), heard.has("anmachen", "an", "anschalten") {
            pendingOffer = .lantern
        } else if let destination = heard.destination, heard.hasStem("flieg") {
            pendingOffer = .travel(destination)
        } else if heard.hasStem("geschichte"), heard.words.count <= 9, !heard.has("oder") {
            pendingOffer = .story
        }
    }

    private mutating func comfort() -> Reply {
        if place == .baumhaus {
            pendingOffer = .lantern
            return Reply(text: line(.fearAtHome), tools: [.setMood(.comfort)])
        }
        pendingOffer = .travel(.baumhaus)
        return Reply(text: line(.fearAway), tools: [.setMood(.comfort)])
    }

    private mutating func accept(_ offer: Offer) -> Reply {
        switch offer {
        case .lantern: Reply(text: line(.lightOn), tools: [.move(.licht_an)])
        case .travel(let place): Reply(text: script.departure(to: place), tools: [.travel(place)])
        case .story: tellStory()
        case .riddle: askRiddle()
        }
    }

    private mutating func tellStory() -> Reply {
        Reply(text: line(.story), tools: [.playNestStory(storyID: nil)])
    }

    // MARK: - Rätsel

    /// Im Flüsterwald ruhige Hörrätsel zu Wind, Wasser und Tieren, sonst Rate-Rätsel.
    private mutating func askRiddle() -> Reply {
        let book = script.raetsel[place == .fluesterwald ? "wald" : "zuhause"] ?? []
        guard !book.isEmpty else { return Reply(text: line(.tellMore)) }
        let riddle = book[riddleIndex % book.count]
        riddleIndex += 1
        riddleMisses = 0
        pendingRiddle = riddle
        return Reply(text: riddle.frage)
    }

    private mutating func check(_ heard: Heard, riddle: Riddle) -> Reply? {
        if heard.hasStem(riddle.richtige) {
            pendingRiddle = nil
            return Reply(text: riddle.richtig, tools: [.behave(.freudensprung)])
        }
        if heard.contains("weiss nicht") || heard.contains("weiß nicht") || heard.contains("sag es") || heard.contains("keine ahnung") {
            pendingRiddle = nil
            return Reply(text: riddle.loesung)
        }
        if heard.contains("noch mal") || heard.has("nochmal", "wiederhole") {
            return Reply(text: riddle.frage)
        }
        // Ein kurzer Satz ist ein Rateversuch; alles Längere ist ein neues Thema.
        guard heard.words.count <= 4, !heard.isQuestion, !heard.has("ratsel", "geschichte", "marchen") else { return nil }
        riddleMisses += 1
        if riddleMisses >= 2 {
            pendingRiddle = nil
            return Reply(text: riddle.loesung)
        }
        return Reply(text: riddle.tipp, tools: [.behave(.nachdenken)])
    }
}

// MARK: - Verstehen

/// Eine Äußerung des Kindes, vereinfacht (klein, ohne Umlautpunkte).
private struct Heard {
    let text: String
    let words: [String]
    private let wordSet: Set<String>
    private let compact: String

    init(_ utterance: String) {
        text = LumiReplyGuard.fold(utterance)
        words = text.split { !$0.isLetter }.map(String.init)
        wordSet = Set(words)
        compact = words.joined()
    }

    func has(_ values: String...) -> Bool { values.contains(where: wordSet.contains) }
    func contains(_ phrase: String) -> Bool { words.joined(separator: " ").contains(phrase) }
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

    /// Der Satz bricht hörbar ab: Das Kind denkt noch nach.
    var soundsUnfinished: Bool {
        guard let last = words.last else { return true }
        return ["und", "oder", "aber", "weil", "dass", "wenn", "dann", "der", "die", "das", "den", "dem", "ein", "eine", "einen",
                "mein", "meine", "meinen", "ich", "im", "in", "zu", "mit", "ah", "ahm", "hm", "also", "von", "fur"].contains(last)
    }

    var isNegated: Bool { has("nicht", "kein", "keine", "keinen", "nie", "niemals") }
    var isQuestion: Bool {
        guard let first = words.first else { return false }
        return ["was", "wer", "wie", "wo", "warum", "wieso", "weshalb", "wann", "gibt", "ist", "wohin", "woher", "welche", "welcher", "welches", "kannst", "hast", "bist", "darf"].contains(first)
    }
    var isYes: Bool { !isNegated && words.count <= 5 && has("ja", "jaa", "jaaa", "jo", "gerne", "gern", "okay", "ok", "klar", "bitte", "au", "genau") }
    var isNo: Bool { words.count <= 5 && has("nein", "ne", "nee", "no", "nicht", "lieber") && destination == nil }

    /// Auch getrennt verstandene Namen wie „Flüster Wald“
    var destination: LumiPlace? {
        if compact.contains("geheime"), compact.contains("baumhaus") { return .geheimesBaumhaus }
        if compact.contains("flusterwald") { return .fluesterwald }
        if compact.contains("wolkenland") { return .wolkenland }
        if compact.contains("marchendorf") { return .maerchendorf }
        if contains("nach hause") || compact.contains("baumhaus") { return .baumhaus }
        if has("wald") { return .fluesterwald }
        return nil
    }

    var wantsTravel: Bool {
        hasStem("flieg", "reis", "verreis", "besuch", "hinflieg") || has("gehen", "gehn", "geh", "los", "will", "wollen", "mochte", "mochten", "bring", "lass")
            || (words.count <= 4 && (contains("ins ") || contains("in den ") || contains("nach hause")))
    }

    var move: LumiMove? {
        if contains("dreh dich") { return .drehen }
        if hasStem("hupf", "spring") { return .huepfen }
        if has("wink", "winke") { return .winken }
        if hasStem("flugel"), hasStem("schlag", "flatter") { return .fluegel_schlagen }
        if has("flieg", "fliege"), words.count <= 5 { return .fliegen }
        return nil
    }
}
