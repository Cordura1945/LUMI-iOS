import Foundation

/// Ereignisse vom Realtime-Modell (Auszug, nur was LUMI braucht).
enum RealtimeServerEvent: Equatable {
    case sessionReady
    case speechStarted
    case speechStopped
    case responseCreated(responseID: String)
    case audioDelta(itemID: String, audio: Data)
    case transcriptDelta(itemID: String, text: String)
    case transcriptDone(itemID: String, text: String)
    case functionCall(callID: String, name: String, arguments: String)
    case responseDone(responseID: String, status: String)
    case error(message: String)
    case ignored(type: String)

    /// Liest ein JSON-Ereignis. Unbekannte oder kaputte Ereignisse werden zu `.ignored`.
    static func parse(_ data: Data) -> RealtimeServerEvent {
        guard
            let object = try? JSONSerialization.jsonObject(with: data),
            let json = object as? [String: Any],
            let type = json["type"] as? String
        else {
            return .ignored(type: "unlesbar")
        }

        switch type {
        case "session.created", "session.updated":
            return .sessionReady
        case "input_audio_buffer.speech_started":
            return .speechStarted
        case "input_audio_buffer.speech_stopped":
            return .speechStopped
        case "response.created":
            let response = json["response"] as? [String: Any]
            return .responseCreated(responseID: response?["id"] as? String ?? "")
        case "response.output_audio.delta", "response.audio.delta":
            guard
                let delta = json["delta"] as? String,
                let audio = Data(base64Encoded: delta)
            else { return .ignored(type: type) }
            return .audioDelta(itemID: json["item_id"] as? String ?? "", audio: audio)
        case "response.output_audio_transcript.delta", "response.audio_transcript.delta":
            guard let delta = json["delta"] as? String else { return .ignored(type: type) }
            return .transcriptDelta(itemID: json["item_id"] as? String ?? "", text: delta)
        case "response.output_audio_transcript.done", "response.audio_transcript.done":
            guard let transcript = json["transcript"] as? String else { return .ignored(type: type) }
            return .transcriptDone(itemID: json["item_id"] as? String ?? "", text: transcript)
        case "response.function_call_arguments.done":
            guard
                let callID = json["call_id"] as? String,
                let name = json["name"] as? String
            else { return .ignored(type: type) }
            return .functionCall(callID: callID, name: name, arguments: json["arguments"] as? String ?? "{}")
        case "response.done":
            let response = json["response"] as? [String: Any]
            return .responseDone(
                responseID: response?["id"] as? String ?? "",
                status: response?["status"] as? String ?? "completed"
            )
        case "error":
            let error = json["error"] as? [String: Any]
            return .error(message: error?["message"] as? String ?? "Unbekannter Fehler")
        default:
            return .ignored(type: type)
        }
    }
}

/// Nachrichten der App an das Realtime-Modell.
enum RealtimeClientEvent: Equatable {
    case appendAudio(Data)
    case createResponse
    case cancelResponse
    case truncate(itemID: String, audioEndMilliseconds: Int)
    case functionOutput(callID: String, output: String)
    case childText(String)
    case systemNote(String)

    var jsonObject: [String: Any] {
        switch self {
        case .appendAudio(let audio):
            return ["type": "input_audio_buffer.append", "audio": audio.base64EncodedString()]
        case .createResponse:
            return ["type": "response.create"]
        case .cancelResponse:
            return ["type": "response.cancel"]
        case .truncate(let itemID, let audioEndMilliseconds):
            return [
                "type": "conversation.item.truncate",
                "item_id": itemID,
                "content_index": 0,
                "audio_end_ms": max(0, audioEndMilliseconds)
            ]
        case .functionOutput(let callID, let output):
            return [
                "type": "conversation.item.create",
                "item": ["type": "function_call_output", "call_id": callID, "output": output]
            ]
        case .childText(let text):
            return Self.message(role: "user", text: text)
        case .systemNote(let text):
            return Self.message(role: "system", text: text)
        }
    }

    var jsonString: String {
        guard
            let data = try? JSONSerialization.data(withJSONObject: jsonObject, options: [.sortedKeys]),
            let string = String(data: data, encoding: .utf8)
        else {
            return "{}"
        }
        return string
    }

    private static func message(role: String, text: String) -> [String: Any] {
        [
            "type": "conversation.item.create",
            "item": [
                "type": "message",
                "role": role,
                "content": [["type": "input_text", "text": text]]
            ]
        ]
    }
}
