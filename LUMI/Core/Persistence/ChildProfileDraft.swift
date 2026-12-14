import Foundation

/// Fehler beim Anlegen oder Ändern eines Kinderprofils.
enum ProfileValidationError: Error, Equatable, Hashable {
    case emptyName
    case nameTooLong
    case invalidNameCharacters
    case ageOutOfRange
    case tooManyTopics
    case profileLimitReached

    var message: String {
        switch self {
        case .emptyName:
            "Bitte einen Vor- oder Rufnamen eingeben."
        case .nameTooLong:
            "Der Name darf höchstens \(ChildProfileDraft.maxNameLength) Zeichen haben."
        case .invalidNameCharacters:
            "Bitte nur Buchstaben, Leerzeichen oder Bindestrich verwenden."
        case .ageOutOfRange:
            "Lumi ist für Kinder von 2 bis 7 Jahren gedacht."
        case .tooManyTopics:
            "Bitte höchstens \(ChildProfileDraft.maxTopics) Lieblingsthemen wählen."
        case .profileLimitReached:
            "Es passen höchstens \(LocalMemoryStore.maxProfiles) Kinder ins Nest."
        }
    }
}

/// Bearbeitbare Kopie eines Kinderprofils. Wird erst nach erfolgreicher Prüfung gespeichert.
struct ChildProfileDraft: Equatable {
    static let maxNameLength = 20
    static let maxTopics = 3
    static let ageRange: ClosedRange<Int> = 2...7
    static let defaultAge = 4

    var name: String
    var age: Int
    var topics: [ChildTopic]
    var avatar: ChildAvatar

    init(name: String = "", age: Int = ChildProfileDraft.defaultAge, topics: [ChildTopic] = [], avatar: ChildAvatar = .star) {
        self.name = name
        self.age = age
        self.topics = topics
        self.avatar = avatar
    }

    init(profile: ChildProfile) {
        self.init(name: profile.name, age: profile.age, topics: profile.favoriteTopics, avatar: profile.avatar)
    }

    /// Name ohne Leerzeichen am Rand und ohne doppelte Leerzeichen.
    var normalizedName: String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    var validationErrors: [ProfileValidationError] {
        var errors: [ProfileValidationError] = []
        let cleanName = normalizedName
        if cleanName.isEmpty {
            errors.append(.emptyName)
        } else {
            if cleanName.count > Self.maxNameLength {
                errors.append(.nameTooLong)
            }
            if !Self.isAllowedName(cleanName) {
                errors.append(.invalidNameCharacters)
            }
        }
        if !Self.ageRange.contains(age) {
            errors.append(.ageOutOfRange)
        }
        if topics.count > Self.maxTopics {
            errors.append(.tooManyTopics)
        }
        return errors
    }

    var isValid: Bool {
        validationErrors.isEmpty
    }

    var canAddMoreTopics: Bool {
        topics.count < Self.maxTopics
    }

    func isSelected(_ topic: ChildTopic) -> Bool {
        topics.contains(topic)
    }

    /// Wählt ein Thema an oder ab. Ein viertes Thema wird ignoriert.
    mutating func toggle(_ topic: ChildTopic) {
        if let index = topics.firstIndex(of: topic) {
            topics.remove(at: index)
        } else if canAddMoreTopics {
            topics.append(topic)
        }
    }

    /// Erlaubt Buchstaben aller Sprachen (inkl. Umlaute), Leerzeichen, Bindestrich und Apostroph.
    static func isAllowedName(_ name: String) -> Bool {
        let extraAllowed: Set<Unicode.Scalar> = [" ", "-", "'", "\u{2019}"]
        return name.unicodeScalars.allSatisfy { scalar in
            CharacterSet.letters.contains(scalar)
                || CharacterSet.nonBaseCharacters.contains(scalar)
                || extraAllowed.contains(scalar)
        }
    }
}
