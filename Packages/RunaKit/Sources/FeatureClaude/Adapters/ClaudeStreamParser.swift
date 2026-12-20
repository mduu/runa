import Foundation

/// Reads the CLI's `stream-json` output, one JSON object in each line. Unknown messages are skipped.
enum ClaudeStreamParser {
    static func events(in line: String) -> [AgentEvent] {
        guard let message = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else {
            return []
        }
        switch message["type"] as? String {
        case "system":
            guard message["subtype"] as? String == "init", let id = message["session_id"] as? String else { return [] }
            return [.started(sessionID: id)]
        case "stream_event": return delta(message["event"] as? [String: Any] ?? [:])
        case "assistant": return activities(message)
        case "user": return writtenFile(message["tool_use_result"] as? [String: Any])
        case "rate_limit_event": return ClaudeUsage(event: message).map { [.usage($0)] } ?? []
        case "result":
            let isError = message["is_error"] as? Bool ?? (message["subtype"] as? String != "success")
            let errors = (message["errors"] as? [String])?.joined(separator: "\n")
            return [.finished(text: message["result"] as? String ?? errors ?? "", isError: isError)]
        default: return []
        }
    }

    private static func delta(_ event: [String: Any]) -> [AgentEvent] {
        switch event["type"] as? String {
        case "content_block_start":
            return (event["content_block"] as? [String: Any])?["type"] as? String == "text" ? [.textBreak] : []
        case "content_block_delta":
            guard let delta = event["delta"] as? [String: Any], delta["type"] as? String == "text_delta",
                let text = delta["text"] as? String
            else { return [] }
            return [.text(text)]
        default: return []
        }
    }

    private static func activities(_ message: [String: Any]) -> [AgentEvent] {
        let content = (message["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
        return content.compactMap { block in
            guard block["type"] as? String == "tool_use" else { return nil }
            let input = block["input"] as? [String: Any]
            let kind: AgentActivity.Kind =
                switch block["name"] as? String {
                case "Read": .reading
                case "Edit", "Write": .writing
                case "Grep", "Glob": .searching
                default: .other
                }
            return .activity(AgentActivity(kind: kind, path: (input?["file_path"] ?? input?["pattern"]) as? String))
        }
    }

    /// `Edit` and `Write` report the file with a patch. `Read` does not.
    private static func writtenFile(_ result: [String: Any]?) -> [AgentEvent] {
        guard let result, result["structuredPatch"] != nil, let path = result["filePath"] as? String else { return [] }
        return [.wroteFile(path: path, before: result["originalFile"] as? String)]
    }
}
