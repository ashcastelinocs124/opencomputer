import ApplicationServices
import AppKit

@MainActor
enum AccessibilityTreeReader {

    static func readFrontmostApp(maxDepth: Int = 4, maxElements: Int = 150) -> [UIElement] {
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
}
