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
        /// Kommt davor, mit dem Namen des Kindes („Na klar, Mia!“)
        var address: String?
        var tools: [LumiToolCall] = []
        var isOpen = false
        /// Geprüftes Wissen, das das Modell zu dieser Frage mitbekommt
        var knowledge: String?
        /// Lumi hat wirklich verstanden, worum es geht (dann darf sie zügig antworten)
        var isUnderstood = true
        /// Verstanden, aber es kann noch etwas kommen („Können wir fliegen … in den Flüsterwald“)
        var mayContinue = false
        /// Das Kind hat sich etwas gewünscht, und Lumi tut es
        var fulfillsWish = false
    }

    typealias Riddle = LumiScript.Riddle

    var place: LumiPlace
    private(set) var pendingOffer: Offer?
    private(set) var pendingRiddle: Riddle?
    /// Lumi hat „Was glaubst du?“ gefragt: Der nächste Satz ist eine Idee des Kindes.
    private(set) var awaitsIdea = false
    private let script: LumiScript
    /// Vorname des Kindes; bleibt auf dem Gerät und wählt nur passende Aufnahmen aus.
    private let childName: String?
    /// Erfüllte Wünsche seit der letzten Anrede
    private var wishesSinceName = 0
    private var riddleMisses = 0
    private var riddleIndex: Int
    /// Wie oft hintereinander Lumi nur zugehört hat
    private var listeningStreak = 0
    /// Zuletzt benutzte Fassung je Situation, damit sich Lumi nicht wiederholt
    private var usedVariants: [String: Int] = [:]
    private var suggestionIndex = 0

    init(place: LumiPlace = .baumhaus, firstRiddle: Int = 0, childName: String? = nil, script: LumiScript = .bundled) {
        self.place = place
        self.childName = childName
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
        let reply = copy.respond(to: utterance)
        return reply.isUnderstood && !reply.mayContinue ? Self.quickPause : min(Self.calmPause, patience)
    }

    /// Die Spracherkennung liefert oft mehrere Lesarten. Ergibt die erste keinen Sinn, zählt die nächste, die Lumi versteht.
    /// Hinweise an Eltern und „Gute Nacht“ gelten nur, wenn sie wirklich in der ersten stehen.
    func bestHearing(of candidates: [String]) -> String {
        guard let first = candidates.first else { return "" }
        func answer(_ text: String) -> Reply {
            var copy = self
            return copy.respond(to: text)
        }
        guard !answer(first).isUnderstood else { return first }
        return candidates.dropFirst().first { candidate in
            let reply = answer(candidate)
            return reply.isUnderstood && !reply.tools.contains { tool in
                switch tool {
                case .alertParents, .triggerGoodnight: true
                default: false
                }
            }
        } ?? first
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

    /// Antwort mit gelegentlicher Anrede. Beim ersten erfüllten Wunsch und dann bei jedem dritten nennt Lumi den Namen,
    /// öfter klänge es unnatürlich.
    mutating func respond(to utterance: String) -> Reply {
        var reply = answer(to: utterance)
        guard let childName else { return reply }
        if reply.tools == [.triggerGoodnight], script.variants(.goodnight).contains(reply.text) {
            reply.text = LumiNames.bundled.sentence(.goodnight, for: childName) ?? reply.text
        } else if reply.fulfillsWish {
            if wishesSinceName % 3 == 0 { reply.address = LumiNames.bundled.sentence(.sure, for: childName) }
            wishesSinceName += 1
        }
        return reply
    }

    private mutating func answer(to utterance: String) -> Reply {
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
        let wish = heard.wish
        if let offer {
            if heard.startsWithYes, fits(wish, offer) { return accept(offer) }
            if wish == nil {
                if heard.isYes { return accept(offer) }
                if heard.isNo { return Reply(text: line(.offerDeclined)) }
            }
        }

        // 3. Aufhören geht immer
        if heard.contains("gute nacht") || heard.contains("schlaf gut") || heard.has("tschuss", "tschus") {
            return Reply(text: line(.goodnight), tools: [.triggerGoodnight])
        }
        if case .lantern(let on) = wish {
            return Reply(text: line(on ? .lightOn : .lightOff), tools: [.move(on ? .licht_an : .licht_aus)], fulfillsWish: true)
        }
        if heard.has("aufhoren", "stopp", "stop") || heard.contains("hor auf") || heard.contains("nicht mehr reden") {
            return Reply(text: line(.stop), tools: [.triggerGoodnight])
        }

        // 4. Reisen: mit Ziel oder einfach los
        switch wish {
        case .travel(let destination):
            return Reply(text: script.departure(to: destination), tools: [.travel(destination)], fulfillsWish: true)
        case .travelAnywhere:
            let destination = nextPlace()
            return Reply(text: script.departure(to: destination), tools: [.travel(destination)], mayContinue: true, fulfillsWish: true)
        case .lantern, .move, nil:
            break
        }
        if heard.asksForInformation, heard.namedPlace == .fluesterwald, place != .fluesterwald,
           let invitation = script.variants(.suggestion).first(where: { $0.contains("Flüsterwald") }) {
            pendingOffer = .travel(.fluesterwald)
            return Reply(text: invitation)
        }

        // 5. Laufendes Rätsel
        if let riddle = pendingRiddle, wish == nil || heard.hasStem(riddle.richtige), let answer = check(heard, riddle: riddle) {
            return answer
        }

        // 6. Bewegungen, Rätsel, Geschichten, Quatsch
        if case .move(let move) = wish {
            return Reply(text: line(move == .kuscheln ? .stroke : .move), tools: [.move(move)], mayContinue: move == .fliegen, fulfillsWish: true)
        }
        if heard.has("ratsel", "raten", "ratselraten"), !heard.isNegated {
            var riddle = askRiddle()
            riddle.fulfillsWish = true
            return riddle
        }
        if heard.namedPlace == nil, heard.hasStem("geschichte", "marchen", "vorles") || (heard.has("erzahl", "erzahle") && heard.words.count <= 4 && !heard.has("witz")), !heard.isNegated {
            return tellStory()
        }
        if heard.has("witz", "witze") { return Reply(text: line(.joke), tools: [.behave(.kichern)], fulfillsWish: true) }
        if heard.has("sing", "singen", "lied") { return Reply(text: line(.song), tools: [.setMood(.happy)], fulfillsWish: true) }
        if heard.has("zahl", "zahle", "zahlen") { return Reply(text: line(.counting), fulfillsWish: true) }

        if heard.contains("was machen wir") || heard.contains("was konnen wir") || heard.contains("was wollen wir") {
            return Reply(text: line(.justYes))
        }
        if heard.contains("was kannst du") { return suggest(isUnderstood: true) }

        // 7. Wer Lumi ist, sagt sie immer gleich ehrlich
        if heard.contains("bist du"), heard.hasStem("echt", "freund", "roboter", "computer", "ki", "mensch") {
            return Reply(text: line(.madeUp))
        }

        // 8. Etwas nicht mögen, nichts tun wollen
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

        // 9. Themen aus dem Drehbuch
        if let topic = bestTopic(for: heard) {
            let text = pick("thema_\(topic.id)", from: topic.antworten)
            if let place = Self.offers[topic.id] { pendingOffer = place }
            let tools = topic.verhalten.flatMap(LumiBehavior.init(rawValue:)).map { [LumiToolCall.behave($0)] } ?? []
            return Reply(text: text, tools: tools, isOpen: true, knowledge: text)
        }

        // 10. Sonst ist Lumi eine gute Zuhörerin
        if wasAwaitingIdea, !heard.isQuestion {
            return Reply(text: line(.praiseIdea), tools: [.behave(.staunen)], isOpen: true, isUnderstood: false)
        }
        // „Kannst du …?“, was Lumi nicht kann: lieber etwas vorschlagen als „Das weiß ich nicht“
        if heard.asksForSomething { return suggest() }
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

    /// Reihum eine andere Welt
    private mutating func nextPlace() -> LumiPlace {
        let places = [LumiPlace.fluesterwald, .wolkenland, .maerchendorf, .geheimesBaumhaus].filter { $0 != place }
        let index = (usedVariants["flug"].map { $0 + 1 } ?? Int.random(in: 0..<places.count)) % places.count
        usedVariants["flug"] = index
        return places[index]
    }

    /// „Ja, flieg!“ passt zum angebotenen Flug, „Ja, hüpf mal!“ nicht zum angebotenen Rätsel.
    private func fits(_ wish: ChildWish?, _ offer: Offer) -> Bool {
        switch (wish, offer) {
        case (nil, _), (.lantern(on: true), .lantern), (.travelAnywhere, .travel), (.move(.fliegen), .travel): true
        case (.travel(let wanted), .travel(let offered)): wanted == offered
        default: false
        }
    }

    private mutating func suggest(isUnderstood: Bool = false) -> Reply {
        let variants = script.variants(.suggestion)
        let offers: [Offer] = [.riddle, .travel(place == .fluesterwald ? .baumhaus : .fluesterwald), .story]
        var index = suggestionIndex % min(variants.count, offers.count)
        // Im Flüsterwald nicht den Flüsterwald vorschlagen
        if place == .fluesterwald, index == 1 { index = 2 }
        suggestionIndex = index + 1
        pendingOffer = offers[index]
        return Reply(text: variants[index], isUnderstood: isUnderstood)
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
