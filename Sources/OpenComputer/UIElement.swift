import Foundation

public struct UIElement: Equatable {
    public let index: Int
    public let role: String
    public let label: String?
    public let value: String?
    public let centerX: Int
    public let centerY: Int
    public let isEnabled: Bool

    public init(index: Int, role: String, label: String?, value: String?, centerX: Int, centerY: Int, isEnabled: Bool) {
        self.index = index
        self.role = role
        self.label = label
        self.value = value
        self.centerX = centerX
        self.centerY = centerY
        self.isEnabled = isEnabled
    }

    /// Human-readable role name: strip "AX" prefix
    private var displayRole: String {
        role.hasPrefix("AX") ? String(role.dropFirst(2)) : role
    }

    public var serialized: String {
        var parts: [String] = ["[\(index)] \(displayRole)"]
        if let label = label {
            parts.append("\"\(label)\"")
        }
        if let value = value {
            parts.append("value=\"\(value)\"")
        }
        parts.append("center=(\(centerX),\(centerY))")
        parts.append(isEnabled ? "enabled" : "disabled")
        return parts.joined(separator: " ")
    }

    public static func serializeAll(_ elements: [UIElement]) -> String {
        elements.map(\.serialized).joined(separator: "\n")
    }
}
