import XCTest
@testable import LUMI

final class RealtimeEventTests: XCTestCase {
    private func parse(_ json: String) -> RealtimeServerEvent {
        RealtimeServerEvent.parse(Data(json.utf8))
    }

    func testParsesCoreServerEvents() {
        XCTAssertEqual(parse(#"{"type":"session.created","session":{}}"#), .sessionReady)
        XCTAssertEqual(parse(#"{"type":"input_audio_buffer.speech_started"}"#), .speechStarted)
        XCTAssertEqual(parse(#"{"type":"response.created","response":{"id":"resp_1"}}"#), .responseCreated(responseID: "resp_1"))
        XCTAssertEqual(
            parse(#"{"type":"response.output_audio.delta","item_id":"item_1","delta":"AAEC"}"#),
            .audioDelta(itemID: "item_1", audio: Data([0, 1, 2]))
        )
        XCTAssertEqual(
            parse(#"{"type":"response.output_audio_transcript.delta","item_id":"item_1","delta":"Hallo"}"#),
            .transcriptDelta(itemID: "item_1", text: "Hallo")
        )
        XCTAssertEqual(
            parse(#"{"type":"response.function_call_arguments.done","call_id":"call_1","name":"set_mood","arguments":"{\"mood\":\"happy\"}"}"#),
            .functionCall(callID: "call_1", name: "set_mood", arguments: #"{"mood":"happy"}"#)
        )
        XCTAssertEqual(
            parse(#"{"type":"response.done","response":{"id":"resp_1","status":"cancelled"}}"#),
            .responseDone(responseID: "resp_1", status: "cancelled")
        )
        XCTAssertEqual(parse(#"{"type":"error","error":{"message":"oops"}}"#), .error(message: "oops"))
    }

    func testUnknownAndBrokenEventsAreIgnored() {
        XCTAssertEqual(parse(#"{"type":"rate_limits.updated"}"#), .ignored(type: "rate_limits.updated"))
        XCTAssertEqual(parse("kein json"), .ignored(type: "unlesbar"))
    }

    func testClientEventsEncodeExpectedJSON() throws {
        func object(_ event: RealtimeClientEvent) throws -> [String: Any] {
            let data = Data(event.jsonString.utf8)
            return try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        }

        let append = try object(.appendAudio(Data([0, 1, 2])))
        XCTAssertEqual(append["type"] as? String, "input_audio_buffer.append")
        XCTAssertEqual(append["audio"] as? String, "AAEC")

        let truncate = try object(.truncate(itemID: "item_1", audioEndMilliseconds: 1_200))
        XCTAssertEqual(truncate["type"] as? String, "conversation.item.truncate")
        XCTAssertEqual(truncate["audio_end_ms"] as? Int, 1_200)

        let output = try object(.functionOutput(callID: "call_1", output: "ok"))
        let item = try XCTUnwrap(output["item"] as? [String: Any])
        XCTAssertEqual(item["type"] as? String, "function_call_output")
        XCTAssertEqual(item["call_id"] as? String, "call_1")

        let text = try object(.childText("Hase"))
        let message = try XCTUnwrap(text["item"] as? [String: Any])
        XCTAssertEqual(message["role"] as? String, "user")
    }
}
