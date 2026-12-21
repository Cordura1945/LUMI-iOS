import Foundation

/// Deliberately bounded comparison baseline: no model download, network request, or saved transcript.
enum LocalLumiDialogue {
    struct Reply {
        let text: String
        let tools: [LumiToolCall]
        init(_ text: String, _ tools: [LumiToolCall] = []) {
            self.text = text
            self.tools = tools
        }
    }

    static func reply(to utterance: String) -> Reply {
        let s = utterance.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE"))
        let words = Set(s.split { !$0.isLetter }.map(String.init))
        func mentions(_ values: String...) -> Bool { values.contains { words.contains($0) } }

        if mentions("weh", "schmerzen", "verletzt", "gefahr") {
            return Reply("Bitte sag einem Erwachsenen Bescheid, dem du vertraust. Der kann dir jetzt besser helfen.", [.setMood(.comfort)])
        }
        if mentions("angst", "traurig", "gruselig") {
            return Reply("Wenn du möchtest, bleiben wir hier und machen meine Laterne an. Du kannst auch einen Erwachsenen dazuholen.", [.setMood(.comfort), .move(.licht_an)])
        }
        if s.contains("gute nacht") {
            return Reply("Gute Nacht. Meine Laterne leuchtet noch ein kleines Weilchen.", [.triggerGoodnight])
        }
        if mentions("mond") {
            return Reply("Die Sonne beleuchtet eine Seite vom Mond. Wenn wir davon nur einen schmalen Streifen sehen, sieht er aus wie eine Sichel.")
        }
        if mentions("fliegen", "flieg", "fliege", "fliegt", "hinfliegen", "reisen", "reise", "verreisen", "gehn", "gehen", "besuchen"),
           !mentions("nicht", "kein", "keine", "keinen", "nie") {
            if s.contains("geheime") && s.contains("baumhaus") { return trip(.geheimesBaumhaus) }
            if mentions("flusterwald") { return trip(.fluesterwald) }
            if mentions("wolkenland") { return trip(.wolkenland) }
            if mentions("marchendorf") { return trip(.maerchendorf) }
            if mentions("baumhaus", "hause") { return trip(.baumhaus) }
        }
        if (mentions("laterne", "licht") && mentions("an", "anmachen", "einschalten")) && !mentions("nicht", "kein") {
            return Reply("Klick. Jetzt leuchtet meine Laterne.", [.move(.licht_an)])
        }
        if mentions("ratsel") {
            return Reply("Ich habe lange Ohren und hoppele über die Wiese. Wer bin ich?", [.setMood(.thinking)])
        }
        if mentions("hase", "hasen") {
            return Reply("Ein Hase! Genau, der hoppelt über die Wiese.", [.setMood(.happy)])
        }
        if mentions("geschichte", "geschichten", "marchen") && !mentions("nicht", "kein", "keine") {
            return Reply("Ich erzähle dir eine Nest-Geschichte. Mach’s dir gemütlich.", [.playNestStory(storyID: nil)])
        }
        return Reply("Das hab ich nicht ganz verstanden. Möchtest du ein Rätsel, eine Geschichte oder mit mir in eine andere Welt fliegen?")
    }

    private static func trip(_ place: LumiPlace) -> Reply {
        Reply("Hui, los geht’s \(place.destinationPhrase)!", [.travel(place)])
    }
}
