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
    case showRiddle(question: String, hint: String?, choices: [String])
    case setQuickChoices([String])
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
    static let maxChoiceLength = 32
    static let maxQuestionLength = 160
    static let maxHintLength = 120
    static let maxTitleLength = 60
    static let maxNoteLength = 160
    static let maxFactWords = 4
    static let maxFactLength = 40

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

        case "show_riddle":
            let question = try requiredText(json["question"], maxLength: maxQuestionLength, field: "question")
            let hint = optionalText(json["hint"], maxLength: maxHintLength)
            let choices = try choiceList(json["choices"], range: 2...3)
            return .showRiddle(question: question, hint: hint, choices: choices)

        case "set_quick_choices":
            let buttons = try choiceList(json["buttons"], range: 0...3)
            return .setQuickChoices(buttons)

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

    private static func choiceList(_ value: Any?, range: ClosedRange<Int>) throws -> [String] {
        guard let raw = value as? [Any] else {
            throw LumiToolError.invalidArguments("Die Auswahl fehlt.")
        }
        var seen = Set<String>()
        let choices = raw.compactMap { clean($0) }.filter { choice in
            choice.count <= maxChoiceLength && seen.insert(choice.lowercased()).inserted
        }
        guard range.contains(choices.count) else {
            throw LumiToolError.invalidArguments("Es braucht \(range.lowerBound) bis \(range.upperBound) kurze Antworten.")
        }
        return choices
    }
}
