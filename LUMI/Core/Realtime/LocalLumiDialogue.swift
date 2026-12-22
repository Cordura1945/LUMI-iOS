import Foundation

/// Lumis geprüfte Dialogregeln auf dem Gerät. Beide Offline-Modi benutzen sie:
/// Sie erkennen Wünsche und lösen als Einzige App-Aktionen aus. Nur wenn `isOpen` gesetzt ist,
/// darf das lokale Modell die Antwort selbst formulieren; `text` bleibt dann der geprüfte Ersatz.
struct LocalLumiDialogue {
    enum Offer: Equatable {
        case lantern
        case travel(LumiPlace)
        case story
    }

    struct Reply: Equatable {
        var text: String
        var tools: [LumiToolCall] = []
        var isOpen = false
        /// Zusatz für das Modell, z. B. geprüftes Wissen
        var hint: String?

        init(_ text: String, _ tools: [LumiToolCall] = [], open: Bool = false, hint: String? = nil) {
            self.text = text
            self.tools = tools
            isOpen = open
            self.hint = hint
        }
    }

    struct Riddle: Equatable {
        let question: String
        /// Wortanfänge, die als richtig gelten (ohne Umlautpunkte)
        let accepted: [String]
        let hint: String
        let solution: String
        /// Antworten zum Antippen
        let choices: [String]
    }

    var place: LumiPlace
    private(set) var pendingOffer: Offer?
    private(set) var pendingRiddle: Riddle?
    private var riddleMisses = 0
    private var riddleIndex: Int

    init(place: LumiPlace = .baumhaus, firstRiddle: Int = 0) {
        self.place = place
        riddleIndex = firstRiddle
    }

    /// Einzelne Äußerung ohne Vorgeschichte.
    static func reply(to utterance: String) -> Reply {
        var dialogue = LocalLumiDialogue()
        return dialogue.respond(to: utterance)
    }

    // MARK: - Antworten

    mutating func respond(to utterance: String) -> Reply {
        let heard = Heard(utterance)
        let offer = pendingOffer
        pendingOffer = nil

        // 1. Schutz zuerst
        if heard.has("weh", "wehgetan", "aua", "schmerzen", "verletzt", "blutet", "blute") {
            return Reply(
                "Oh, das tut mir leid. Bitte geh gleich zu einem Erwachsenen, dem du vertraust, und zeig es ihm.",
                [.setMood(.comfort), .alertParents(category: .pain, note: "Dein Kind hat von Schmerzen oder einer Verletzung gesprochen.")]
            )
        }
        if heard.has("gefahr", "gefahrlich", "hilfe", "brennt") {
            return Reply(
                "Bitte hol jetzt gleich einen Erwachsenen, dem du vertraust. Der kann dir helfen.",
                [.setMood(.comfort), .alertParents(category: .danger, note: "Dein Kind hat von einer Gefahr gesprochen oder um Hilfe gebeten.")]
            )
        }
        if heard.hasStem("angst", "grusel", "furcht", "panik"), !heard.contains("keine angst") {
            return comfort(isGreat: heard.contains("grosse angst") || heard.contains("große angst") || heard.has("panik"))
        }

        // 2. Antwort auf ein Angebot
        if let offer {
            if heard.isYes { return accept(offer) }
            if heard.isNo { return Reply("Ist gut. Dann bleiben wir einfach hier.") }
        }

        // 3. Aufhören geht immer
        if heard.contains("gute nacht") || heard.contains("schlaf gut") || heard.has("tschuss", "tschus") {
            return Reply("Gute Nacht. Schlaf gut.", [.triggerGoodnight])
        }
        if heard.has("aufhoren", "stopp", "stop") || heard.contains("hor auf") || heard.contains("nicht mehr reden") {
            return Reply("Ist gut. Wir hören auf. Bis irgendwann.", [.triggerGoodnight])
        }

        // 4. Reisen
        if !heard.isQuestion, !heard.isNegated, let destination = heard.destination, heard.wantsTravel {
            return Reply("Hui, los geht’s \(destination.destinationPhrase)!", [.travel(destination)])
        }

        // 5. Laterne
        if heard.has("laterne", "lampe", "licht"), !heard.isNegated {
            if heard.has("aus", "ausmachen", "ausschalten") {
                return Reply("Klick. Jetzt ist meine Laterne aus.", [.move(.licht_aus)])
            }
            if heard.has("an", "anmachen", "einschalten", "anschalten") {
                return Reply("Klick. Jetzt leuchtet meine Laterne.", [.move(.licht_an)])
            }
        }

        // 6. Laufendes Rätsel
        if let riddle = pendingRiddle, let answer = check(heard, riddle: riddle) {
            return answer
        }

        // 7. Bewegungen
        if !heard.isNegated, !heard.isQuestion, let move = heard.move {
            return Reply("Huiii!", [.move(move)])
        }

        // 8. Rätsel und Geschichten
        if heard.has("ratsel", "raten"), !heard.isNegated {
            return askRiddle()
        }
        if heard.hasStem("geschichte", "marchen") || (heard.has("erzahl", "erzahle") && heard.words.count <= 4), !heard.isNegated {
            return Reply("Ich erzähle dir eine Nest-Geschichte. Mach’s dir gemütlich.", [.playNestStory(storyID: nil)])
        }

        // 9. Wer Lumi ist, sagt sie immer gleich ehrlich
        if heard.contains("bist du") && heard.hasStem("echt", "freund", "roboter", "computer", "ki", "mensch") {
            return Reply("Ich bin eine ausgedachte Eule in dieser App. Wir können zusammen spielen, und echte Freunde hast du draußen bei dir.")
        }

        // 10. Etwas nicht mögen, nichts tun wollen
        if heard.isNegated, heard.has("mag", "will", "mochte") {
            if heard.hasStem("wald", "flusterwald", "dunk") {
                pendingOffer = .lantern
                return Reply(
                    "Dann bleiben wir am Fenster. Soll ich meine Laterne anmachen?",
                    [.setMood(.comfort)],
                    open: true,
                    hint: "Das Kind mag den dunklen Wald nicht. Sag, dass ihr dann hier am Fenster bleibt, und frag, ob du deine Laterne anmachen sollst."
                )
            }
            return Reply("Das ist in Ordnung. Wir müssen gar nichts machen.", open: true, hint: "Das Kind möchte das nicht. Nimm es an, ohne es zu überreden.")
        }
        if heard.has("nichts"), heard.has("will", "mochte", "machen") {
            return Reply("Dann machen wir einfach nichts. Ich sitze hier und schaue aus dem Fenster.", open: true, hint: "Das Kind möchte nichts tun. Bleib einfach ruhig bei ihm.")
        }

        // 11. Freies Gespräch
        if let card = Self.knowledge.first(where: { heard.hasStem($0.topic) && ($0.context.isEmpty || heard.hasStem($0.context)) }) {
            return Reply(card.answer, open: true, hint: "Geprüftes Wissen: \(card.answer) Erkläre es dem Kind in deinen Worten.")
        }
        if heard.has("traurig", "geweint", "allein", "alleine") {
            return Reply("Das tut mir leid. Magst du mir davon erzählen? Du kannst auch jemanden holen, der dich in den Arm nimmt.", [.setMood(.comfort)], open: true, hint: "Das Kind ist traurig. Hör zu und schlag vor, einen vertrauten Erwachsenen dazuzuholen.")
        }
        return Reply("Das weiß ich nicht genau. Möchtest du ein Rätsel, eine Geschichte oder einfach aus dem Fenster schauen?", open: true)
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

    private mutating func comfort(isGreat: Bool) -> Reply {
        var tools: [LumiToolCall] = [.setMood(.comfort)]
        if isGreat {
            tools.append(.alertParents(category: .fear, note: "Dein Kind hat von großer Angst gesprochen."))
            return Reply("Ich bin hier. Bitte hol dir jemanden dazu, dem du vertraust. Dann ist es gleich nicht mehr so schlimm.", tools)
        }
        if place == .baumhaus {
            pendingOffer = .lantern
            return Reply("Dann bleiben wir am Fenster. Soll ich meine Laterne anmachen?", tools)
        }
        pendingOffer = .travel(.baumhaus)
        return Reply("Das ist in Ordnung. Wollen wir nach Hause ins Baumhaus fliegen?", tools)
    }

    private mutating func accept(_ offer: Offer) -> Reply {
        switch offer {
        case .lantern: Reply("Klick. Jetzt leuchtet meine Laterne.", [.move(.licht_an)])
        case .travel(let place): Reply("Hui, los geht’s \(place.destinationPhrase)!", [.travel(place)])
        case .story: Reply("Ich erzähle dir eine Nest-Geschichte. Mach’s dir gemütlich.", [.playNestStory(storyID: nil)])
        }
    }

    // MARK: - Geprüftes Wissen

    struct KnowledgeCard {
        let topic: [String]
        /// Mindestens eins dieser Wörter muss zusätzlich vorkommen (leer = Thema genügt)
        let context: [String]
        let answer: String
    }

    /// Kleine Modelle erfinden Fakten. Zu häufigen Kinderfragen bekommen sie deshalb die richtige Antwort mit.
    static let knowledge = [
        KnowledgeCard(topic: ["mond"], context: [], answer: "Der Mond ist immer rund, aber die Sonne beleuchtet nur eine Seite. Sehen wir davon einen schmalen Streifen, sieht er aus wie eine Banane."),
        KnowledgeCard(topic: ["igel"], context: ["stachel", "warum"], answer: "Die Stacheln schützen den Igel. Wenn er sich zu einer Kugel rollt, mag ihn niemand anfassen."),
        KnowledgeCard(topic: ["frosch", "frosche"], context: ["friss", "isst", "fress"], answer: "Frösche fressen kleine Tiere wie Fliegen, Käfer und Würmer."),
        KnowledgeCard(topic: ["stern"], context: ["viele", "was"], answer: "Sterne sind weit entfernte Sonnen. Es gibt so viele, dass niemand sie alle zählen kann."),
        KnowledgeCard(topic: ["regenbogen"], context: [], answer: "Ein Regenbogen entsteht, wenn die Sonne in Regentropfen scheint. Dann sieht man die Farben, die im Licht stecken."),
        KnowledgeCard(topic: ["eule"], context: ["schlaf", "nacht", "wach"], answer: "Viele Eulen schlafen am Tag und sind nachts wach. Sie hören und sehen im Dunkeln sehr gut.")
    ]

    // MARK: - Rätsel

    /// Im Flüsterwald ruhige Hörrätsel zu Wind, Wasser und Tieren, sonst Tierrätsel.
    private mutating func askRiddle() -> Reply {
        let book = place == .fluesterwald ? Self.listeningRiddles : Self.animalRiddles
        let riddle = book[riddleIndex % book.count]
        riddleIndex += 1
        riddleMisses = 0
        pendingRiddle = riddle
        return Reply(riddle.question, [.setMood(.thinking)])
    }

    private mutating func check(_ heard: Heard, riddle: Riddle) -> Reply? {
        if heard.hasStem(riddle.accepted) {
            pendingRiddle = nil
            return Reply("Ja, \(riddle.solution)!", [.setMood(.happy)])
        }
        if heard.contains("weiss nicht") || heard.contains("weiß nicht") || heard.contains("sag es") || heard.contains("keine ahnung") {
            pendingRiddle = nil
            return Reply("Das macht nichts. Es war \(riddle.solution).")
        }
        if heard.contains("noch mal") || heard.has("nochmal", "wiederhole") {
            return Reply(riddle.question)
        }
        // Ein kurzer Satz ist ein Rateversuch; alles Längere ist ein neues Thema.
        guard heard.words.count <= 4, !heard.isQuestion, !heard.has("ratsel", "geschichte", "marchen") else { return nil }
        riddleMisses += 1
        if riddleMisses >= 2 {
            pendingRiddle = nil
            return Reply("Eine schöne Idee. Ich hatte an etwas anderes gedacht: Es war \(riddle.solution).")
        }
        return Reply("Das könnte auch sein. \(riddle.hint)", [.setMood(.thinking)])
    }

    static let animalRiddles = [
        Riddle(question: "Ich habe lange Ohren und hoppele über die Wiese. Wer bin ich?", accepted: ["hase", "kaninchen", "hasi"],
               hint: "Es knabbert gern an Möhren.", solution: "der Hase", choices: ["Hase", "Fisch", "Igel"]),
        Riddle(question: "Ich trage mein Haus auf dem Rücken und bin ganz langsam. Wer bin ich?", accepted: ["schneck"],
               hint: "Wo ich krieche, glitzert eine Spur.", solution: "die Schnecke", choices: ["Pferd", "Schnecke", "Vogel"]),
        Riddle(question: "Ich habe viele Stacheln und rolle mich zu einer Kugel. Wer bin ich?", accepted: ["igel"],
               hint: "Im Herbst raschele ich im Laub.", solution: "der Igel", choices: ["Katze", "Ente", "Igel"])
    ]

    static let listeningRiddles = [
        Riddle(question: "Hör mal in Gedanken: plitsch, platsch, gluck. Es läuft leise über kleine Steine. Was ist das?", accepted: ["bach", "wasser", "fluss"],
               hint: "Man kann die Füße hineinhalten.", solution: "der Bach", choices: ["Bach", "Wind", "Frosch"]),
        Riddle(question: "Hör mal: schhhh. Die Blätter wackeln, aber niemand ist zu sehen. Was ist das?", accepted: ["wind"],
               hint: "Er pustet auch deine Haare durcheinander.", solution: "der Wind", choices: ["Specht", "Wind", "Bach"]),
        Riddle(question: "Hör mal: quak, quak. Etwas Kleines, Grünes sitzt am Wasser. Wer ist das?", accepted: ["frosch", "frosche"],
               hint: "Es kann weit hüpfen.", solution: "der Frosch", choices: ["Eule", "Wind", "Frosch"])
    ]

    // MARK: - Märchen ohne Modell

    /// Kleines Märchen aus drei gewählten Dingen („einen Schlüssel“, „den Mond“ …).
    static func fairyTale(with things: [String]) -> String {
        guard things.count == 3 else { return "Such dir unten drei Bilder aus. Dann erzähle ich dir ein kleines Märchen." }
        return "Es war einmal eine kleine Maus im Märchendorf. Vor ihrer Tür entdeckte sie \(things[0]). "
            + "Sie ging neugierig weiter und fand hinter der Bücherei \(things[1]). "
            + "Am Abend sah sie oben auf dem Hügel \(things[2]). "
            + "Da rief sie alle Nachbarn, und sie staunten zusammen. Dann gingen alle müde und zufrieden nach Hause."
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

    var isNegated: Bool { has("nicht", "kein", "keine", "keinen", "nie", "niemals") }
    var isQuestion: Bool {
        guard let first = words.first else { return false }
        return ["was", "wer", "wie", "wo", "warum", "wieso", "weshalb", "wann", "gibt", "ist"].contains(first)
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
