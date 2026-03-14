import AppKit
import CoreGraphics

@MainActor
enum ActionExecutor {

    static func execute(_ action: AgentAction, elements: [UIElement]) {
        switch action.action {
        case .click:
            guard let idx = action.elementIndex, idx < elements.count else { return }
            clickAt(x: elements[idx].centerX, y: elements[idx].centerY)
        case .doubleClick:
            guard let idx = action.elementIndex, idx < elements.count else { return }
            doubleClickAt(x: elements[idx].centerX, y: elements[idx].centerY)
        case .type:
            guard let text = action.text else { return }
            typeString(text)
        case .keyCombo:
            guard let keys = action.keys, !keys.isEmpty else { return }
            pressKeyCombo(keys)
        case .scroll:
            scroll(direction: action.scrollDirection ?? "down", amount: action.scrollAmount ?? 3)
        case .openApp:
            guard let name = action.appName else { return }
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            } else {
                // Fallback: search /Applications for the app by name
                let appURL = URL(fileURLWithPath: "/Applications/\(name).app")
                if FileManager.default.fileExists(atPath: appURL.path) {
                    NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
                }
            }
        case .done, .error:
            break
        }
    }

    // MARK: - Mouse

    private static func clickAt(x: Int, y: Int) {
        let point = CGPoint(x: x, y: y)
        let source = CGEventSource(stateID: .hidSystemState)
        guard let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        else { return }
        down.post(tap: .cghidEventTap)
        usleep(20_000)
        up.post(tap: .cghidEventTap)
    }

    private static func doubleClickAt(x: Int, y: Int) {
        let point = CGPoint(x: x, y: y)
        let source = CGEventSource(stateID: .hidSystemState)
        for clickCount: Int64 in [1, 2] {
            guard let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
                  let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
            else { return }
            down.setIntegerValueField(.mouseEventClickState, value: clickCount)
            up.setIntegerValueField(.mouseEventClickState, value: clickCount)
            down.post(tap: .cghidEventTap)
            usleep(20_000)
            up.post(tap: .cghidEventTap)
            usleep(20_000)
        }
    }

    // MARK: - Keyboard

    private static func typeString(_ text: String) {
        let source = CGEventSource(stateID: .hidSystemState)
        for scalar in text.unicodeScalars {
            var char = UniChar(scalar.value)
            guard let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
            else { continue }
            down.keyboardSetUnicodeString(stringLength: 1, unicodeString: &char)
            up.keyboardSetUnicodeString(stringLength: 1, unicodeString: &char)
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            usleep(1500)
        }
    }

    private static func pressKeyCombo(_ keys: [String]) {
        let source = CGEventSource(stateID: .hidSystemState)
        var flags: CGEventFlags = []
        var virtualKey: CGKeyCode = 0

        for key in keys {
            switch key.lowercased() {
            case "command", "cmd": flags.insert(.maskCommand)
            case "shift": flags.insert(.maskShift)
            case "option", "alt": flags.insert(.maskAlternate)
            case "control", "ctrl": flags.insert(.maskControl)
            default: virtualKey = keyCodeFor(key)
            }
        }

        guard let down = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: false)
        else { return }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        usleep(20_000)
        up.post(tap: .cghidEventTap)
    }

    private static func keyCodeFor(_ key: String) -> CGKeyCode {
        switch key.lowercased() {
        case "a": return 0x00; case "b": return 0x0B; case "c": return 0x08
        case "d": return 0x02; case "e": return 0x0E; case "f": return 0x03
        case "g": return 0x05; case "h": return 0x04; case "i": return 0x22
        case "j": return 0x26; case "k": return 0x28; case "l": return 0x25
        case "m": return 0x2E; case "n": return 0x2D; case "o": return 0x1F
        case "p": return 0x23; case "q": return 0x0C; case "r": return 0x0F
        case "s": return 0x01; case "t": return 0x11; case "u": return 0x20
        case "v": return 0x09; case "w": return 0x0D; case "x": return 0x07
        case "y": return 0x10; case "z": return 0x06
        case "0": return 0x1D; case "1": return 0x12; case "2": return 0x13
        case "3": return 0x14; case "4": return 0x15; case "5": return 0x17
        case "6": return 0x16; case "7": return 0x1A; case "8": return 0x1C
        case "9": return 0x19
        case "return", "enter": return 0x24
        case "tab": return 0x30
        case "space": return 0x31
        case "delete", "backspace": return 0x33
        case "escape", "esc": return 0x35
        case "up": return 0x7E; case "down": return 0x7F
        case "left": return 0x7B; case "right": return 0x7C
        default: return 0x00
        }
    }

    // MARK: - Scroll

    private static func scroll(direction: String, amount: Int) {
        let dy: Int32 = direction.lowercased() == "up" ? Int32(amount) : -Int32(amount)
        guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: dy, wheel2: 0, wheel3: 0) else { return }
        event.post(tap: .cghidEventTap)
    }
}
