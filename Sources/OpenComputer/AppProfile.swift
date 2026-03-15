import Foundation

// MARK: - ProfilePath

struct ProfilePath {
    let roles: [String]
    let description: String
    var isStale: Bool

    init(roles: [String], description: String, isStale: Bool = false) {
        self.roles = roles
        self.description = description
        self.isStale = isStale
    }
}

// MARK: - AppProfile

struct AppProfile {
    let bundleID: String
    let appName: String
    var lastMapped: Date
    var highPriorityPaths: [ProfilePath]
    var lowPriorityPaths: [ProfilePath]
    var skipRoles: [String]

    // MARK: - Computed Properties

    var hasStaleEntries: Bool {
        highPriorityPaths.contains(where: \.isStale) || lowPriorityPaths.contains(where: \.isStale)
    }

    // MARK: - Depth Logic

    /// Returns the max traversal depth for a given role at a given tree path.
    ///
    /// If the current tree path is a prefix of (or matches) a high-priority profile path,
    /// return 10. Same logic for low-priority returns 2. Default is 6.
    func maxDepth(forRole role: String, atPath path: [String]) -> Int {
        let currentPath = path + [role]

        for profilePath in highPriorityPaths {
            if isPrefix(currentPath, of: profilePath.roles) || isPrefix(profilePath.roles, of: currentPath) {
                return 10
            }
        }

        for profilePath in lowPriorityPaths {
            if isPrefix(currentPath, of: profilePath.roles) || isPrefix(profilePath.roles, of: currentPath) {
                return 2
            }
        }

        return 6
    }

    // MARK: - Skip Logic

    /// Returns true if the role is in skipRoles AND both label and value are nil.
    func shouldSkipRecording(role: String, label: String?, value: String?) -> Bool {
        skipRoles.contains(role) && label == nil && value == nil
    }

    // MARK: - Private Helpers

    /// Returns true if `candidate` is a prefix of `target` (element-wise).
    private func isPrefix(_ candidate: [String], of target: [String]) -> Bool {
        guard candidate.count <= target.count else { return false }
        for i in 0..<candidate.count {
            if candidate[i] != target[i] { return false }
        }
        return true
    }

    // MARK: - Disk IO

    static func profilesDirectory() -> URL {
        // Store profiles in the project directory for easy access
        let bundle = Bundle.main.bundlePath
        // Walk up from .build/debug/OpenComputer to project root
        var url = URL(fileURLWithPath: bundle)
        while url.path != "/" {
            let profilesDir = url.appendingPathComponent("profiles")
            let sourcesDir = url.appendingPathComponent("Sources")
            if FileManager.default.fileExists(atPath: sourcesDir.path) {
                return profilesDir
            }
            url = url.deletingLastPathComponent()
        }
        // Fallback: next to the executable
        return URL(fileURLWithPath: bundle).deletingLastPathComponent().appendingPathComponent("profiles")
    }

    static func load(bundleID: String) -> AppProfile? {
        let dir = profilesDirectory()
        let file = dir.appendingPathComponent("\(bundleID).md")

        guard let contents = try? String(contentsOf: file, encoding: .utf8) else {
            return nil
        }

        return parse(contents, bundleID: bundleID)
    }

    func save() {
        let dir = AppProfile.profilesDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(bundleID).md")
        let content = serialize()
        try? content.write(to: file, atomically: true, encoding: .utf8)
    }

    // MARK: - Serialization

    func serialize() -> String {
        var lines: [String] = []

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let dateString = formatter.string(from: lastMapped)

        lines.append("# \(appName) (\(bundleID))")
        lines.append("**Last mapped:** \(dateString)")
        lines.append("")

        lines.append("## High-priority branches (depth 10)")
        for path in highPriorityPaths {
            let rolesString = path.roles.joined(separator: " > ")
            lines.append("- \(rolesString) \u{2192} \(path.description)")
        }
        lines.append("")

        lines.append("## Low-priority branches (depth 2)")
        for path in lowPriorityPaths {
            let rolesString = path.roles.joined(separator: " > ")
            lines.append("- \(rolesString) \u{2192} \(path.description)")
        }
        lines.append("")

        lines.append("## Skip (don't record, just recurse)")
        for role in skipRoles {
            lines.append("- \(role) with no label/value")
        }
        lines.append("")

        return lines.joined(separator: "\n")
    }

    // MARK: - Parsing

    static func parse(_ text: String, bundleID: String) -> AppProfile? {
        let lines = text.components(separatedBy: .newlines)

        // Parse header: "# AppName (bundleID)"
        guard let headerLine = lines.first, headerLine.hasPrefix("# ") else {
            return nil
        }
        let header = String(headerLine.dropFirst(2))
        let appName: String
        if let parenRange = header.range(of: " (", options: .backwards) {
            appName = String(header[header.startIndex..<parenRange.lowerBound])
        } else {
            appName = header
        }

        // Parse date: "**Last mapped:** 2026-03-14"
        var lastMapped = Date()
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("**Last mapped:**") {
                let dateStr = String(trimmed.dropFirst("**Last mapped:**".count))
                    .trimmingCharacters(in: .whitespaces)
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyy-MM-dd"
                if let date = formatter.date(from: dateStr) {
                    lastMapped = date
                }
                break
            }
        }

        // Parse sections
        var highPriority: [ProfilePath] = []
        var lowPriority: [ProfilePath] = []
        var skipRoles: [String] = []

        enum Section { case none, high, low, skip }
        var currentSection = Section.none

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("## High-priority") {
                currentSection = .high
                continue
            } else if trimmed.hasPrefix("## Low-priority") {
                currentSection = .low
                continue
            } else if trimmed.hasPrefix("## Skip") {
                currentSection = .skip
                continue
            }

            guard trimmed.hasPrefix("- ") else { continue }
            let content = String(trimmed.dropFirst(2))

            switch currentSection {
            case .high:
                if let path = parseProfilePath(content) {
                    highPriority.append(path)
                }
            case .low:
                if let path = parseProfilePath(content) {
                    lowPriority.append(path)
                }
            case .skip:
                // Format: "AXGroup with no label/value"
                let parts = content.components(separatedBy: " with no label/value")
                if let role = parts.first, !role.isEmpty {
                    skipRoles.append(role)
                }
            case .none:
                break
            }
        }

        return AppProfile(
            bundleID: bundleID,
            appName: appName,
            lastMapped: lastMapped,
            highPriorityPaths: highPriority,
            lowPriorityPaths: lowPriority,
            skipRoles: skipRoles
        )
    }

    /// Parses a line like "AXWindow > AXGroup > AXWebArea → main web content"
    private static func parseProfilePath(_ text: String) -> ProfilePath? {
        // Split on " → " (unicode arrow)
        let arrowSeparator = " \u{2192} "
        guard let arrowRange = text.range(of: arrowSeparator) else {
            return nil
        }

        let rolesString = String(text[text.startIndex..<arrowRange.lowerBound])
        let description = String(text[arrowRange.upperBound...])

        let roles = rolesString
            .components(separatedBy: " > ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        guard !roles.isEmpty else { return nil }

        return ProfilePath(roles: roles, description: description)
    }
}
