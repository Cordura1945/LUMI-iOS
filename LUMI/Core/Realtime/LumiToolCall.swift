import Foundation

/// Lumis Stimmung. Steuert, welcher Videoclip läuft.
enum LumiMood: String, CaseIterable, Equatable {
    case hello
    case listening
    case speaking
    case thinking
    case happy
    case comfort
    case sleepy
}

/// Bewegung der Figur auf Zuruf (`lumi_bewegung`). Die Schritte der 3D-Figur stehen in `LumiMove.steps`.
enum LumiMove: String, CaseIterable, Equatable {
    /// Pirouette auf der Stelle
    case drehen
    /// Kurz hochfliegen und landen
    case fliegen
    /// Drehen, im Raum herumfliegen, landen
    case rundflug
    /// Freudenhüpfer
    case huepfen
    case links_huepfen
    case rechts_huepfen
    case zur_mitte_huepfen
    /// Mit den Flügeln schlagen
    case fluegel_schlagen
    case winken
    case nicken
    case kopf_schuetteln
    case blinzeln
    /// Kopf schief halten und lauschen
    case zuhoeren
    case kuscheln
    case troesten
    case abheben
    case landen
    case nach_oben
    case nach_unten
    case nach_links
    case nach_rechts
    case zur_mitte
    /// Kurz einnicken und wieder aufwachen (zum Spaß, nicht zum Schlafengehen)
    case nickerchen
    case licht_an
    case licht_aus
}

/// Grund für einen Eltern-Hinweis (`alert_parents`).
enum ParentAlertCategory: String, CaseIterable, Equatable {
    case pain
    case danger
    case fear
    case other

    var title: String {
        switch self {
        case .pain: "Schmerzen oder Verletzung"
        case .danger: "Gefahr"
        case .fear: "Große Angst"
        case .other: "Sorge"
        }
    }

    var systemImage: String {
        switch self {
        case .pain: "bandage.fill"
        case .danger: "exclamationmark.triangle.fill"
        case .fear: "heart.fill"
        case .other: "bell.fill"
        }
    }
}

/// Geprüfte Bildschirm-Signale des Modells.
enum LumiToolCall: Equatable {
    case setMood(LumiMood)
    /// Bewegung der Figur (drehen, fliegen, hüpfen, winken …)
    case move(LumiMove)
    /// Freier deutscher Bewegungsbefehl, z. B. „hüpf zweimal nach links und dreh dich“ (3D-Figur)
    case command(String)
    /// Gefühl zeigen und beim Sprechen halten (3D-Figur), Stärke 0,2 … 1
    case feel(LumiEmotion, strength: Double)
    /// Zwei Gefühle zugleich, fließend gemischt (3D-Figur)
    case mix([LumiEmotion: Double])
    /// Ganzer Verhaltensablauf, z. B. Mitgefühl auf „Ich bin traurig“ (3D-Figur)
    case behave(LumiBehavior)
    /// Mit dem Kind in eine Spielwelt oder nach Hause fliegen (`lumi_welt`)
    case travel(LumiPlace)
    /// Gesichtsausdruck (älteres Werkzeug `lumi_gesicht`, bleibt für ältere Agenten-Stände)
    case face(LumiPuppetMood)
    /// Fertig aufgenommene Nest-Geschichte starten (`nil` = Lumi sucht eine aus)
    case playNestStory(storyID: String?)
    case setStoryTitle(String)
    case rememberFact(String)
    case alertParents(category: ParentAlertCategory, note: String)
    case triggerGoodnight
}

enum LumiToolError: Error, Equatable {
    case unknownTool(String)
    case invalidArguments(String)

    /// Rückmeldung an das Modell (es soll den Fehler nicht dem Kind vorlesen).
    var modelFeedback: String {
        switch self {
        case .unknownTool(let name): "Fehler: Das Werkzeug \(name) gibt es nicht. Sprich einfach weiter mit dem Kind."
        case .invalidArguments(let reason): "Fehler: \(reason) Sprich einfach weiter mit dem Kind."
        }
    }
}

/// Prüft die Argumente der Tool-Calls streng, bevor irgendetwas angezeigt oder gespeichert wird.
enum LumiToolParser {
    static let maxStoryIDLength = 32
    static let maxTitleLength = 60
    static let maxNoteLength = 160
    static let maxFactWords = 4
    static let maxFactLength = 40
    static let maxCommandLength = 160
    static let defaultStrength = 0.8
    static let strengthRange = 0.2...1.0

    /// Begriffe, die auf sensible Daten hindeuten. Solche Fakten werden nie gespeichert.
    static let blockedFactTerms = [
        "straße", "strasse", "adresse", "wohnt", "wohne", "hausnummer", "postleitzahl",
        "schule", "kindergarten", "kita", "telefon", "handy", "nummer", "passwort",
        "geheim", "nachname", "krank", "medikament", "arzt", "krankenhaus", "@"
    ]

    static func parse(name: String, arguments: String) throws -> LumiToolCall {
        let json = try decodeArguments(arguments)

        switch name {
        case "set_mood":
            guard let raw = json["mood"] as? String, let mood = LumiMood(rawValue: raw) else {
                throw LumiToolError.invalidArguments("Unbekannte Stimmung.")
            }
            return .setMood(mood)

        case "lumi_bewegung":
            // Mehrere Schritte als Satz („folge“ + befehl) haben Vorrang vor einer einzelnen Bewegung.
            if let command = clean(json["befehl"]) {
                guard command.count <= maxCommandLength else {
                    throw LumiToolError.invalidArguments("Der Befehl ist zu lang.")
                }
                return .command(command)
            }
            guard let raw = json["bewegung"] as? String, let move = LumiMove(rawValue: raw) else {
                throw LumiToolError.invalidArguments("Unbekannte Bewegung.")
            }
            return .move(move)

        case "lumi_gefuehl":
            guard let raw = json["gefuehl"] as? String, let emotion = LumiEmotion(rawValue: raw) else {
                throw LumiToolError.invalidArguments("Unbekanntes Gefühl.")
            }
            let level = strength(json["staerke"])
            if let rawSecond = json["zweites_gefuehl"] as? String, !rawSecond.isEmpty {
                guard let second = LumiEmotion(rawValue: rawSecond) else {
                    throw LumiToolError.invalidArguments("Unbekanntes zweites Gefühl.")
                }
                if second != emotion, second != .ruhig, emotion != .ruhig {
                    let share = share(json["mischung"])
                    return .mix([emotion: (1 - share) * level, second: share * level])
                }
            }
            return .feel(emotion, strength: level)

        case "lumi_verhalten":
            guard let raw = json["verhalten"] as? String, let behavior = LumiBehavior(rawValue: raw) else {
                throw LumiToolError.invalidArguments("Unbekanntes Verhalten.")
            }
            return .behave(behavior)

        case "lumi_welt":
            guard let raw = clean(json["welt"]), let place = LumiPlace(spoken: raw) else {
                throw LumiToolError.invalidArguments("Unbekannte Welt.")
            }
            return .travel(place)

        case "lumi_gesicht":
            guard let raw = json["gesicht"] as? String, let face = LumiPuppetMood(rawValue: raw) else {
                throw LumiToolError.invalidArguments("Unbekanntes Gesicht.")
            }
            return .face(face)

        case "play_nest_story":
            guard let raw = clean(json["story"])?.lowercased() else {
                throw LumiToolError.invalidArguments("Das Feld story fehlt.")
            }
            // Unbekannte Werte (auch "any") lassen die App eine Geschichte auswählen.
            return .playNestStory(storyID: raw == "any" ? nil : String(raw.prefix(maxStoryIDLength)))

        case "set_story_title":
            return .setStoryTitle(try requiredText(json["title"], maxLength: maxTitleLength, field: "title"))

        case "remember_fact":
            let fact = try requiredText(json["fact"], maxLength: maxFactLength, field: "fact")
            guard isHarmlessFact(fact) else {
                throw LumiToolError.invalidArguments("Dieser Fakt wird aus Datenschutzgründen nicht gespeichert.")
            }
            return .rememberFact(fact)

        case "alert_parents":
            let category = (json["reason_category"] as? String).flatMap(ParentAlertCategory.init(rawValue:)) ?? .other
            let note = optionalText(json["short_note"], maxLength: maxNoteLength) ?? category.title
            return .alertParents(category: category, note: note)

        case "trigger_goodnight":
            return .triggerGoodnight

        default:
            throw LumiToolError.unknownTool(name)
        }
    }

    /// Höchstens 4 Wörter, keine Ziffern, keine Hinweise auf Adresse, Schule, Telefon o. Ä.
    static func isHarmlessFact(_ fact: String) -> Bool {
        let words = fact.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty, words.count <= maxFactWords, fact.count <= maxFactLength else { return false }
        guard !fact.contains(where: \.isNumber) else { return false }
        let lowered = fact.lowercased()
        return !blockedFactTerms.contains { lowered.contains($0) }
    }

    // MARK: - Hilfsfunktionen

    /// Anteil des zweiten Gefühls (0,1 … 0,9); fehlt er, je zur Hälfte.
    private static func share(_ value: Any?) -> Double {
        guard let number = number(value) else { return 0.5 }
        return min(max(number, 0.1), 0.9)
    }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let value as NSNumber: value.doubleValue.isFinite ? value.doubleValue : nil
        case let value as String: Double(value.replacingOccurrences(of: ",", with: "."))
        default: nil
        }
    }

    /// Stärke eines Gefühls: Zahl oder Zahl als Text, auf 0,2 … 1 begrenzt; fehlt sie, gilt 0,8.
    private static func strength(_ value: Any?) -> Double {
        let number: Double?
        switch value {
        case let value as NSNumber: number = value.doubleValue
        case let value as String: number = Double(value.replacingOccurrences(of: ",", with: "."))
        default: number = nil
        }
        guard let number, number.isFinite else { return defaultStrength }
        return min(max(number, strengthRange.lowerBound), strengthRange.upperBound)
    }

    private static func decodeArguments(_ arguments: String) throws -> [String: Any] {
        let trimmed = arguments.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return [:] }
        guard
            let data = trimmed.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data),
            let json = object as? [String: Any]
        else {
            throw LumiToolError.invalidArguments("Die Argumente sind kein gültiges JSON.")
        }
        return json
    }

    private static func clean(_ value: Any?) -> String? {
        guard let text = value as? String else { return nil }
        let collapsed = text
            .components(separatedBy: .newlines)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed.isEmpty ? nil : collapsed
    }

    private static func requiredText(_ value: Any?, maxLength: Int, field: String) throws -> String {
        guard let text = clean(value) else {
            throw LumiToolError.invalidArguments("Das Feld \(field) fehlt.")
        }
        guard text.count <= maxLength else {
            throw LumiToolError.invalidArguments("Das Feld \(field) ist zu lang.")
        }
        return text
    }

    private static func optionalText(_ value: Any?, maxLength: Int) -> String? {
        guard let text = clean(value) else { return nil }
        return String(text.prefix(maxLength))
    }
}
