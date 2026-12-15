import XCTest
@testable import LUMI

final class TokenServiceTests: XCTestCase {
    private func response(
        provider: String = "elevenlabs",
        token: String = "eyJhbGciOiJIUzI1NiJ9.eyJyb29tIjoibHVtaSJ9.c2lnbmF0dXJl",
        variables: String = #"{"child_age":"4","age_style":"ganz kurze Sätze","child_topics":"Sterne"}"#
    ) -> Data {
        Data(#"{"provider":"\#(provider)","conversation_token":"\#(token)","dynamic_variables":\#(variables)}"#.utf8)
    }

    func testAcceptsConversationGrant() throws {
        let grant = try TokenService.decodeGrant(from: response())
        XCTAssertEqual(grant.conversationToken, "eyJhbGciOiJIUzI1NiJ9.eyJyb29tIjoibHVtaSJ9.c2lnbmF0dXJl")
        XCTAssertEqual(grant.dynamicVariables["child_age"], "4")
        XCTAssertEqual(grant.dynamicVariables["child_topics"], "Sterne")
        XCTAssertEqual(Set(grant.dynamicVariables.keys), ConversationGrant.allowedVariables)
    }

    func testRejectsOtherProvidersAndRealAPIKeys() {
        XCTAssertThrowsError(try TokenService.decodeGrant(from: response(provider: "openai")))
        XCTAssertThrowsError(try TokenService.decodeGrant(from: response(token: "sk_abc123")))
        XCTAssertThrowsError(try TokenService.decodeGrant(from: response(token: "")))
        XCTAssertThrowsError(try TokenService.decodeGrant(from: response(token: "abc def")))
    }

    func testRejectsUnknownOrMissingVariables() {
        XCTAssertThrowsError(try TokenService.decodeGrant(from: response(
            variables: #"{"child_age":"4","age_style":"x","child_topics":"y","child_name":"Mia"}"#
        )))
        XCTAssertThrowsError(try TokenService.decodeGrant(from: response(variables: #"{"child_age":"4"}"#)))
        XCTAssertThrowsError(try TokenService.decodeGrant(from: response(
            variables: #"{"child_age":4,"age_style":"x","child_topics":"y"}"#
        )))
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
        XCTAssertTrue(json.contains("\"provider\":\"elevenlabs\""))
    }

    func testVoicesMapToElevenLabsVoices() {
        XCTAssertEqual(ParentSettingsLimits.defaultVoice, .bright)
        XCTAssertEqual(LumiVoice.bright.title, "Mini")
        XCTAssertEqual(LumiVoice.bright.elevenLabsVoiceID, "hO2yZ8lxM3axUxL8OeKX")
        XCTAssertEqual(LumiVoice.calm.title, "Milly")
        XCTAssertEqual(LumiVoice.calm.elevenLabsVoiceID, "VD1if7jDVYtAKs4P0FIY")
        XCTAssertEqual(Set(LumiVoice.allCases.map(\.elevenLabsVoiceID)).count, LumiVoice.allCases.count)
    }
}
