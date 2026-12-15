import XCTest
@testable import LUMI

final class TokenServiceTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func response(secret: String = "ek_abc", expiresIn: TimeInterval = 60, model: String = "gpt-realtime") -> Data {
        let json = #"{"client_secret":"\#(secret)","expires_at":\#(Int(now.timeIntervalSince1970 + expiresIn)),"model":"\#(model)"}"#
        return Data(json.utf8)
    }

    func testAcceptsShortLivedEphemeralToken() throws {
        let token = try TokenService.decodeToken(from: response(), now: now)
        XCTAssertEqual(token.value, "ek_abc")
        XCTAssertEqual(token.model, "gpt-realtime")
        XCTAssertEqual(token.websocketURL.absoluteString, "wss://api.openai.com/v1/realtime?model=gpt-realtime")
    }

    func testRejectsLongLivedOrExpiredTokens() {
        XCTAssertThrowsError(try TokenService.decodeToken(from: response(expiresIn: 600), now: now)) { error in
            XCTAssertEqual(error as? TokenServiceError, .tokenLifetimeTooLong)
        }
        XCTAssertThrowsError(try TokenService.decodeToken(from: response(expiresIn: -5), now: now)) { error in
            XCTAssertEqual(error as? TokenServiceError, .tokenExpired)
        }
    }

    func testRejectsRealAPIKeysAndOddModels() {
        XCTAssertThrowsError(try TokenService.decodeToken(from: response(secret: "sk-proj-123"), now: now))
        XCTAssertThrowsError(try TokenService.decodeToken(from: response(model: "gpt realtime&x=1"), now: now))
    }

    func testConfigurationRequiresHTTPS() {
        XCTAssertNil(TokenServiceConfiguration(endpoint: "", clientToken: "x"))
        XCTAssertNil(TokenServiceConfiguration(endpoint: "http://example.com/session", clientToken: "x"))
        XCTAssertNotNil(TokenServiceConfiguration(endpoint: "https://lumi.example.workers.dev/session", clientToken: "x"))
    }

    func testProfileSendsNoNameOrFacts() throws {
        let child = ChildProfile(name: "Mia", age: 4, favoriteTopics: [.stars], avatar: .hare)
        child.rememberedFacts = ["Mag Igel"]
        let profile = RealtimeSessionProfile(child: child, settings: ParentSettings())
        let json = try XCTUnwrap(String(data: JSONEncoder().encode(profile), encoding: .utf8))
        XCTAssertFalse(json.contains("Mia"))
        XCTAssertFalse(json.contains("Igel"))
        XCTAssertTrue(json.contains("\"child_age\":4"))
        XCTAssertTrue(json.contains("\"ui\":\"voice\""))
    }
}
