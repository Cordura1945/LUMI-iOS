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

    enum CodingKeys: String, CodingKey {
        case childAge = "child_age"
        case topics
        case voice
        case speechRate = "speech_rate"
        case listeningPatienceSeconds = "listening_patience_seconds"
        case interaction = "ui"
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

/// Kurzlebiges Sitzungs-Token für genau ein Gespräch.
struct RealtimeToken: Equatable {
    let value: String
    let expiresAt: Date
    let model: String

    var websocketURL: URL {
        var components = URLComponents()
        components.scheme = "wss"
        components.host = "api.openai.com"
        components.path = "/v1/realtime"
        components.queryItems = [URLQueryItem(name: "model", value: model)]
        guard let url = components.url else {
            preconditionFailure("Die Realtime-Adresse ist fest vorgegeben und immer gültig")
        }
        return url
    }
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
    case tokenLifetimeTooLong
    case tokenExpired
}

/// Holt vor jedem Gespräch ein Ephemeral Token (TTL ≤ 90 s) vom eigenen LUMI-Backend.
struct TokenService {
    static let maxTokenLifetime: TimeInterval = 90
    /// Toleranz für leicht abweichende Uhren
    static let clockTolerance: TimeInterval = 10

    let configuration: TokenServiceConfiguration
    let urlSession: URLSession

    init(configuration: TokenServiceConfiguration, urlSession: URLSession = .shared) {
        self.configuration = configuration
        self.urlSession = urlSession
    }

    func fetchToken(for profile: RealtimeSessionProfile, now: Date = .now) async throws -> RealtimeToken {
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
        return try Self.decodeToken(from: data, now: now)
    }

    /// Prüft die Antwort des Token-Servers: nur `ek_`-Tokens mit kurzer Laufzeit werden akzeptiert.
    static func decodeToken(from data: Data, now: Date) throws -> RealtimeToken {
        guard
            let object = try? JSONSerialization.jsonObject(with: data),
            let json = object as? [String: Any],
            let value = json["client_secret"] as? String,
            value.hasPrefix("ek_"),
            let expiresAtSeconds = (json["expires_at"] as? NSNumber)?.doubleValue,
            let model = json["model"] as? String,
            isValidModelName(model)
        else {
            throw TokenServiceError.invalidResponse
        }

        let expiresAt = Date(timeIntervalSince1970: expiresAtSeconds)
        let lifetime = expiresAt.timeIntervalSince(now)
        guard lifetime > 0 else {
            throw TokenServiceError.tokenExpired
        }
        guard lifetime <= maxTokenLifetime + clockTolerance else {
            throw TokenServiceError.tokenLifetimeTooLong
        }
        return RealtimeToken(value: value, expiresAt: expiresAt, model: model)
    }

    static func isValidModelName(_ model: String) -> Bool {
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-._")
        return !model.isEmpty && model.count <= 64 && model.allSatisfy { allowed.contains($0) }
    }
}
