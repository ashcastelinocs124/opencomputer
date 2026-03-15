import ApplicationServices
import AppKit

struct StructuralNode {
    let role: String
    let childCount: Int
    let depth: Int
    var children: [StructuralNode]

    func dump(indent: Int = 0) -> String {
        let prefix = String(repeating: "  ", count: indent)
        let line = "\(prefix)\(role) (\(childCount) children)"
        var result = [line]
        for child in children {
            result.append(child.dump(indent: indent + 1))
        }
        return result.joined(separator: "\n")
    }
}

@MainActor
enum AccessibilityTreeReader {

    static func readFrontmostApp(maxDepth: Int = 6, maxElements: Int = 200) -> [UIElement] {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return [] }
        let appElement = AXUIElementCreateApplication(frontApp.processIdentifier)
        var elements: [UIElement] = []
        var index = 0
        walkElement(appElement, depth: 0, maxDepth: maxDepth, elements: &elements, index: &index, maxElements: maxElements)
        return elements
    }

    private static func walkElement(
        _ element: AXUIElement,
        depth: Int,
        maxDepth: Int,
        elements: inout [UIElement],
        index: inout Int,
        maxElements: Int
    ) {
        guard depth <= maxDepth, index < maxElements else { return }

        let role = attribute(element, kAXRoleAttribute) as? String
        let title = attribute(element, kAXTitleAttribute) as? String
        let label = attribute(element, kAXDescriptionAttribute) as? String
        let value = attribute(element, kAXValueAttribute) as? String
        let enabled = attribute(element, kAXEnabledAttribute) as? Bool ?? true

        var posValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posValue)
        AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue)

        if let role = role, let posValue = posValue, let sizeValue = sizeValue {
            var point = CGPoint.zero
            var size = CGSize.zero
            AXValueGetValue(posValue as! AXValue, .cgPoint, &point)
            AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)

            if size.width > 1 && size.height > 1 {
                let displayLabel = title ?? label
                let centerX = Int(point.x + size.width / 2)
                let centerY = Int(point.y + size.height / 2)

                let el = UIElement(
                    index: index,
                    role: role,
                    label: displayLabel,
                    value: value,
                    centerX: centerX,
                    centerY: centerY,
                    isEnabled: enabled
                )
                elements.append(el)
                index += 1
            }
        }

        guard let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] else { return }
        for child in children {
            guard index < maxElements else { break }
            walkElement(child, depth: depth + 1, maxDepth: maxDepth, elements: &elements, index: &index, maxElements: maxElements)
        }
    }

    private static func attribute(_ element: AXUIElement, _ attr: String) -> CFTypeRef? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, attr as CFString, &value)
        return value
    }

    // MARK: - Structural Scan (lightweight, no UIElement construction)

    static func structuralScan(maxDepth: Int = 8) -> StructuralNode? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return nil }
        let appElement = AXUIElementCreateApplication(frontApp.processIdentifier)
        return scanStructure(appElement, depth: 0, maxDepth: maxDepth)
    }

    private static func scanStructure(_ element: AXUIElement, depth: Int, maxDepth: Int) -> StructuralNode? {
        guard depth <= maxDepth else { return nil }
        guard let role = attribute(element, kAXRoleAttribute) as? String else { return nil }
        let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
        let childNodes = children.compactMap { scanStructure($0, depth: depth + 1, maxDepth: maxDepth) }
        return StructuralNode(
            role: role,
            childCount: children.count,
            depth: depth,
            children: childNodes
        )
    }

    // MARK: - Profile-Guided Walker

    /// Read the frontmost app's accessibility tree using an `AppProfile` to control
    /// traversal depth per-branch and skip wrapper nodes.
    ///
    /// Returns the collected elements and a flag indicating whether any profile paths
    /// were detected as stale (i.e., the live tree diverged from recorded expectations).
    static func readFrontmostApp(profile: AppProfile) -> (elements: [UIElement], stalePaths: Bool) {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return ([], false) }
        let appElement = AXUIElementCreateApplication(frontApp.processIdentifier)
        var elements: [UIElement] = []
        var index = 0
        var mutableProfile = profile
        guidedWalk(
            appElement,
            depth: 0,
            currentPath: [],
            profile: &mutableProfile,
            elements: &elements,
            index: &index,
            maxElements: 300
        )
        return (elements, mutableProfile.hasStaleEntries)
    }

    /// Recursively walk the accessibility tree, using the profile to decide depth limits,
    /// wrapper skipping, and staleness detection at each node.
    private static func guidedWalk(
        _ element: AXUIElement,
        depth: Int,
        currentPath: [String],
        profile: inout AppProfile,
        elements: inout [UIElement],
        index: inout Int,
        maxElements: Int
    ) {
        guard index < maxElements else { return }

        guard let role = attribute(element, kAXRoleAttribute) as? String else { return }

        let path = currentPath + [role]

        // Determine max depth for this branch using profile
        let allowedDepth = profile.maxDepth(forRole: role, atPath: currentPath)
        guard depth <= allowedDepth else { return }

        // Path-level staleness detection
        validatePathStaleness(role: role, atPath: currentPath, profile: &profile)

        let title = attribute(element, kAXTitleAttribute) as? String
        let label = attribute(element, kAXDescriptionAttribute) as? String
        let value = attribute(element, kAXValueAttribute) as? String
        let enabled = attribute(element, kAXEnabledAttribute) as? Bool ?? true

        // Wrapper skipping: recurse but don't record
        let shouldSkip = profile.shouldSkipRecording(role: role, label: title ?? label, value: value)

        if !shouldSkip {
            var posValue: CFTypeRef?
            var sizeValue: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posValue)
            AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue)

            if let posValue = posValue, let sizeValue = sizeValue {
                var point = CGPoint.zero
                var size = CGSize.zero
                AXValueGetValue(posValue as! AXValue, .cgPoint, &point)
                AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)

                if size.width > 1 && size.height > 1 {
                    let displayLabel = title ?? label
                    let centerX = Int(point.x + size.width / 2)
                    let centerY = Int(point.y + size.height / 2)

                    let el = UIElement(
                        index: index,
                        role: role,
                        label: displayLabel,
                        value: value,
                        centerX: centerX,
                        centerY: centerY,
                        isEnabled: enabled
                    )
                    elements.append(el)
                    index += 1
                }
            }
        }

        // Recurse into children
        guard let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] else { return }
        for child in children {
            guard index < maxElements else { break }
            guidedWalk(child, depth: depth + 1, currentPath: path, profile: &profile, elements: &elements, index: &index, maxElements: maxElements)
        }
    }

    /// Check if the current role breaks a profile path expectation. If so, mark that path stale.
    /// Only checks when we've confirmed at least one role on the path (depth >= 2),
    /// because at depth 1 the empty prefix matches everything — causing false staleness.
    private static func validatePathStaleness(role: String, atPath path: [String], profile: inout AppProfile) {
        let currentPath = path + [role]
        let depth = currentPath.count

        // Need at least one confirmed match before we can detect divergence
        guard depth >= 2 else { return }

        for i in 0..<profile.highPriorityPaths.count {
            let pp = profile.highPriorityPaths[i]
            guard !pp.isStale else { continue }
            guard depth <= pp.roles.count else { continue }

            // Check if we're on this path's trajectory (prefix up to previous depth must match)
            let prefixMatches = currentPath.prefix(depth - 1).elementsEqual(pp.roles.prefix(depth - 1))
            if prefixMatches {
                // We're following this path. Does the current role match what the profile expects?
                if pp.roles[depth - 1] != role {
                    NSLog("⚠️ Profile path stale: expected %@ at depth %d, got %@", pp.roles[depth - 1], depth, role)
                    profile.highPriorityPaths[i].isStale = true
                }
            }
        }
    }
}
