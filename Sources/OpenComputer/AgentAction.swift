import Foundation

public enum AgentActionType: String, Codable, Equatable {
    case click
    case doubleClick
    case type
    case keyCombo
    case scroll
    case openApp
    case done
    case error
}

public struct AgentAction: Equatable {
    public let thought: String
    public let action: AgentActionType
    public let elementIndex: Int?
    public let text: String?
    public let keys: [String]?
    public let scrollDirection: String?
    public let scrollAmount: Int?
    public let appName: String?
    public let summary: String?

    public static func parse(from jsonString: String) throws -> AgentAction {
        guard let data = jsonString.data(using: .utf8),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let thought = json["thought"] as? String,
              let actionStr = json["action"] as? String,
              let actionType = AgentActionType(rawValue: actionStr)
        else {
            throw AgentActionError.invalidFormat
        }

        let params = json["params"] as? [String: Any] ?? [:]

        return AgentAction(
            thought: thought,
            action: actionType,
            elementIndex: params["element_index"] as? Int,
            text: params["text"] as? String,
            keys: params["keys"] as? [String],
            scrollDirection: params["direction"] as? String,
            scrollAmount: params["amount"] as? Int,
            appName: params["app_name"] as? String,
            summary: params["summary"] as? String
        )
    }
}

public enum AgentActionError: Error {
    case invalidFormat
}
