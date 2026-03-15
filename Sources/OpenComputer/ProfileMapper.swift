import Foundation
import AppKit

@MainActor
enum ProfileMapper {

    static func mapApp(openAIService: OpenAIService) async -> AppProfile? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              let bundleID = frontApp.bundleIdentifier else { return nil }
        let appName = frontApp.localizedName ?? bundleID

        guard let tree = AccessibilityTreeReader.structuralScan(maxDepth: 8) else { return nil }
        let treeDump = tree.dump()

        let prompt = """
        You are analyzing the accessibility tree of a macOS application to create a navigation map.

        App: \(appName) (\(bundleID))

        Here is the full tree (depth 8, roles and child counts only — no content):

        \(treeDump)

        Identify:
        1. HIGH-PRIORITY branches — where interactive content lives (lists, text fields, scroll areas, web content). These get deep exploration.
        2. LOW-PRIORITY branches — static/structural (menu bars, toolbars). These get shallow exploration.
        3. SKIP nodes — wrapper containers with no label/value that should not be recorded but still recursed into.

        Respond in this exact format (one per line, no extra text):
        HIGH: AXWindow > AXGroup > AXWebArea (main content)
        LOW: AXMenuBar (native menus)
        SKIP: AXGroup
        """

        let messages: [[String: String]] = [
            ["role": "user", "content": prompt]
        ]

        guard let response = try? await openAIService.chat(messages: messages, model: Config.mappingModel) else {
            return nil
        }

        return parseResponse(response, bundleID: bundleID, appName: appName)
    }

    static func parseResponse(_ response: String, bundleID: String, appName: String) -> AppProfile {
        var highPaths: [ProfilePath] = []
        var lowPaths: [ProfilePath] = []
        var skipRoles: [String] = []

        for line in response.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("HIGH:") {
                if let pp = parsePathLine(String(trimmed.dropFirst(5))) {
                    highPaths.append(pp)
                }
            } else if trimmed.hasPrefix("LOW:") {
                if let pp = parsePathLine(String(trimmed.dropFirst(4))) {
                    lowPaths.append(pp)
                }
            } else if trimmed.hasPrefix("SKIP:") {
                let role = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
                if !role.isEmpty { skipRoles.append(role) }
            }
        }

        return AppProfile(
            bundleID: bundleID,
            appName: appName,
            lastMapped: Date(),
            highPriorityPaths: highPaths,
            lowPriorityPaths: lowPaths,
            skipRoles: skipRoles
        )
    }

    /// Parse "AXWindow > AXGroup > AXWebArea (main content)" into ProfilePath
    private static func parsePathLine(_ line: String) -> ProfilePath? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }

        var pathStr = trimmed
        var description = ""
        if let parenRange = trimmed.range(of: " (") {
            pathStr = String(trimmed[trimmed.startIndex..<parenRange.lowerBound])
            description = String(trimmed[parenRange.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: ")"))
        }

        let roles = pathStr.components(separatedBy: " > ").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !roles.isEmpty else { return nil }
        return ProfilePath(roles: roles, description: description)
    }
}
