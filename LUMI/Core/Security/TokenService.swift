import Foundation

/// Was die App dem eigenen Token-Server pro Gespräch mitteilt.
/// Bewusst ohne Namen, Fakten oder Geräte-IDs: nur Alter, Lieblingsthemen und Lumis Einstellungen.
struct RealtimeSessionProfile: Equatable, Encodable {
    let childAge: Int
    let topics: [String]
    let voice: String
    let speechRate: Double
    let listeningPatienceSeconds: Double
    /// Vollbild-App ohne Knöpfe: Der Token-Server gibt Lumi dann nur Sprach-Werkzeuge (inkl. Nest-Geschichten).
    let interaction = "voice"
    /// Lumis Stimme kommt vom ElevenLabs-Agenten.
    let provider = "elevenlabs"

    enum CodingKeys: String, CodingKey {
        case childAge = "child_age"
        case topics
        case voice
        case speechRate = "speech_rate"
        case listeningPatienceSeconds = "listening_patience_seconds"
        case interaction = "ui"
        case provider
    }

    init(child: ChildProfile, settings: ParentSettings) {
        childAge = child.age
        topics = child.favoriteTopics.map(\.rawValue)
        voice = settings.voice.rawValue
        speechRate = ParentSettingsLimits.clamp(settings.speechRate, to: ParentSettingsLimits.speechRate)
        listeningPatienceSeconds = ParentSettingsLimits.clamp(settings.listeningPatienceSeconds, to: ParentSettingsLimits.listeningPatience)
    }

    init(childAge: Int, topics: [String], voice: String, speechRate: Double, listeningPatienceSeconds: Double) {
        self.childAge = childAge
        self.topics = topics
        self.voice = voice
        self.speechRate = speechRate
        self.listeningPatienceSeconds = listeningPatienceSeconds
    }
}

/// Zugang für genau ein Gespräch mit Lumis ElevenLabs-Agenten: ein kurzlebiger Gesprächs-Token
/// und die Werte für die Platzhalter im Agenten-Prompt (nur Alter, Altersstil und Themen).
struct ConversationGrant: Equatable {
    static let allowedVariables: Set<String> = ["child_age", "age_style", "child_topics"]
    static let maxTokenLength = 8_192
    static let maxVariableLength = 600

    let conversationToken: String
    let dynamicVariables: [String: String]
}

/// Adresse des Token-Servers und Kennung der App. Kommt aus den Build-Einstellungen (Info.plist),
/// nie aus dem Quellcode. Ein API-Schlüssel des Sprachmodells ist hier ausdrücklich nicht enthalten.
struct TokenServiceConfiguration: Equatable {
    static let endpointKey = "LUMITokenServerURL"
    static let clientTokenKey = "LUMIClientToken"

    let endpoint: URL
    let clientToken: String

    init?(endpoint: String?, clientToken: String?) {
        guard
            let endpoint = endpoint?.trimmingCharacters(in: .whitespacesAndNewlines),
            let url = URL(string: endpoint),
            url.scheme == "https",
            url.host?.isEmpty == false
        else { return nil }
        self.endpoint = url
        self.clientToken = clientToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    static func fromBundle(_ bundle: Bundle = .main) -> TokenServiceConfiguration? {
        TokenServiceConfiguration(
            endpoint: bundle.object(forInfoDictionaryKey: endpointKey) as? String,
            clientToken: bundle.object(forInfoDictionaryKey: clientTokenKey) as? String
        )
    }
}

enum TokenServiceError: Error, Equatable {
    case notConfigured
    case httpStatus(Int)
    case invalidResponse
}

/// Holt vor jedem Gespräch einen kurzlebigen Gesprächs-Token vom eigenen LUMI-Backend.
/// Der ElevenLabs-API-Key liegt nur dort und erreicht die App nie.
struct TokenService {
    let configuration: TokenServiceConfiguration
    let urlSession: URLSession

    init(configuration: TokenServiceConfiguration, urlSession: URLSession = .shared) {
        self.configuration = configuration
        self.urlSession = urlSession
    }

    func fetchGrant(for profile: RealtimeSessionProfile) async throws -> ConversationGrant {
        var request = URLRequest(url: configuration.endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(configuration.clientToken, forHTTPHeaderField: "X-Lumi-Client")
        request.httpBody = try JSONEncoder().encode(profile)

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TokenServiceError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw TokenServiceError.httpStatus(http.statusCode)
        }
        return try Self.decodeGrant(from: data)
    }

    /// Prüft die Antwort des Token-Servers: nur ein ElevenLabs-Gesprächstoken ohne Leerzeichen
    /// und ausschließlich die drei bekannten Prompt-Variablen werden akzeptiert.
    static func decodeGrant(from data: Data) throws -> ConversationGrant {
        guard
            let object = try? JSONSerialization.jsonObject(with: data),
            let json = object as? [String: Any],
            json["provider"] as? String == "elevenlabs",
            let token = json["conversation_token"] as? String,
            isPlausibleToken(token),
            let rawVariables = json["dynamic_variables"] as? [String: Any]
        else {
            throw TokenServiceError.invalidResponse
        }

        var variables: [String: String] = [:]
        for (key, value) in rawVariables {
            guard
                ConversationGrant.allowedVariables.contains(key),
                let text = value as? String,
                text.count <= ConversationGrant.maxVariableLength
            else {
                throw TokenServiceError.invalidResponse
            }
            variables[key] = text
        }
        guard Set(variables.keys) == ConversationGrant.allowedVariables else {
            throw TokenServiceError.invalidResponse
        }
        return ConversationGrant(conversationToken: token, dynamicVariables: variables)
    }

    static func isPlausibleToken(_ token: String) -> Bool {
        !token.isEmpty
            && token.count <= ConversationGrant.maxTokenLength
            && !token.hasPrefix("sk_")
            && !token.hasPrefix("sk-")
            && token.unicodeScalars.allSatisfy { $0.isASCII && !CharacterSet.whitespacesAndNewlines.contains($0) }
    }
}
