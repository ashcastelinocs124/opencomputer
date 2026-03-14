# Open Computer Agent Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Build an autonomous macOS computer-control agent. User types a task via hotkey → GPT-5 reads the accessibility tree and decides actions → app executes clicks/keystrokes/app launches in a loop → spacebar stops it.

**Architecture:** Hotkey (Cmd+Shift+Space) triggers a floating input panel → user types task → AgentLoop reads the AX tree, serializes elements with center coordinates, sends to GPT-5, parses action JSON, executes via CGEvent, repeats until done or spacebar pressed. Floating overlay narrates each step.

**Tech Stack:** Swift 5.9, SPM, macOS Accessibility API (AXUIElement), CGEvent, AppKit (NSPanel, NSEvent), OpenAI GPT-5 chat completions API.

---

### Task 1: Project scaffold + initial commit

**Files:**
- Already created: `Package.swift`, `Resources/Info.plist`, `.gitignore`, `CLAUDE.md`, `learnings.md`, `memory.md`
- Create: `Sources/OpenComputer/main.swift` (minimal entry point)
- Create: `Sources/OpenComputerLib/Placeholder.swift` (so lib target compiles)
- Create: `Tests/OpenComputerTests/PlaceholderTests.swift`

**Step 1: Create minimal entry point**

```swift
// Sources/OpenComputer/main.swift
import AppKit

let app = NSApplication.shared
app.run()
```

**Step 2: Create lib placeholder**

```swift
// Sources/OpenComputerLib/Placeholder.swift
// Placeholder so the library target compiles.
```

**Step 3: Create test placeholder**

```swift
// Tests/OpenComputerTests/PlaceholderTests.swift
import XCTest

final class PlaceholderTests: XCTestCase {
    func testPlaceholder() {
        XCTAssertTrue(true)
    }
}
```

**Step 4: Verify build + test**

Run: `cd /Users/ash/Desktop/funprojects/opencomputer && swift build && swift test`
Expected: BUILD SUCCEEDED, All tests passed

**Step 5: Commit**

```bash
git add -A
git commit -m "chore: initial project scaffold with lib + test targets"
```

---

### Task 2: Config (API key loading)

**Files:**
- Create: `Sources/OpenComputer/Config.swift`

**Step 1: Implement Config**

```swift
// Sources/OpenComputer/Config.swift
import Foundation

enum Config {
    static let maxTokens = 2048
    static let apiTimeout: TimeInterval = 60

    static var apiKey: String? {
        let supportDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/OpenComputer")
        let envFile = supportDir.appendingPathComponent(".env")

        guard let contents = try? String(contentsOf: envFile, encoding: .utf8) else {
            return nil
        }

        for line in contents.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("OPENAI_API_KEY=") {
                let value = String(trimmed.dropFirst("OPENAI_API_KEY=".count))
                let cleaned = value.trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                return cleaned.isEmpty ? nil : cleaned
            }
        }
        return nil
    }
}
```

**Step 2: Verify build**

Run: `swift build`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add Sources/OpenComputer/Config.swift
git commit -m "feat: add Config with API key loading from .env"
```

---

### Task 3: AgentAction model + JSON parsing (TDD)

**Files:**
- Already created: `Sources/OpenComputerLib/AgentAction.swift`
- Create: `Tests/OpenComputerTests/AgentActionTests.swift`

**Step 1: Write failing tests**

```swift
// Tests/OpenComputerTests/AgentActionTests.swift
import XCTest
@testable import OpenComputerLib

final class AgentActionTests: XCTestCase {

    func testParseClickAction() throws {
        let json = """
        {"thought":"Click the submit button","action":"click","params":{"element_index":2}}
        """
        let action = try AgentAction.parse(from: json)
        XCTAssertEqual(action.thought, "Click the submit button")
        XCTAssertEqual(action.action, .click)
        XCTAssertEqual(action.elementIndex, 2)
    }

    func testParseTypeAction() throws {
        let json = """
        {"thought":"Type search query","action":"type","params":{"text":"hello world"}}
        """
        let action = try AgentAction.parse(from: json)
        XCTAssertEqual(action.action, .type)
        XCTAssertEqual(action.text, "hello world")
    }

    func testParseKeyComboAction() throws {
        let json = """
        {"thought":"Open new tab","action":"keyCombo","params":{"keys":["command","t"]}}
        """
        let action = try AgentAction.parse(from: json)
        XCTAssertEqual(action.action, .keyCombo)
        XCTAssertEqual(action.keys, ["command", "t"])
    }

    func testParseOpenAppAction() throws {
        let json = """
        {"thought":"Open Safari","action":"openApp","params":{"app_name":"Safari"}}
        """
        let action = try AgentAction.parse(from: json)
        XCTAssertEqual(action.action, .openApp)
        XCTAssertEqual(action.appName, "Safari")
    }

    func testParseDoneAction() throws {
        let json = """
        {"thought":"Task complete","action":"done","params":{"summary":"Opened Safari and searched"}}
        """
        let action = try AgentAction.parse(from: json)
        XCTAssertEqual(action.action, .done)
        XCTAssertEqual(action.summary, "Opened Safari and searched")
    }

    func testParseErrorAction() throws {
        let json = """
        {"thought":"Cannot find element","action":"error","params":{"summary":"Button not found"}}
        """
        let action = try AgentAction.parse(from: json)
        XCTAssertEqual(action.action, .error)
        XCTAssertEqual(action.summary, "Button not found")
    }

    func testParseScrollAction() throws {
        let json = """
        {"thought":"Scroll down","action":"scroll","params":{"direction":"down","amount":3}}
        """
        let action = try AgentAction.parse(from: json)
        XCTAssertEqual(action.action, .scroll)
        XCTAssertEqual(action.scrollDirection, "down")
        XCTAssertEqual(action.scrollAmount, 3)
    }

    func testParseDoubleClickAction() throws {
        let json = """
        {"thought":"Select word","action":"doubleClick","params":{"element_index":5}}
        """
        let action = try AgentAction.parse(from: json)
        XCTAssertEqual(action.action, .doubleClick)
        XCTAssertEqual(action.elementIndex, 5)
    }

    func testParseInvalidJSON() {
        XCTAssertThrowsError(try AgentAction.parse(from: "not json"))
    }

    func testParseUnknownAction() {
        let json = """
        {"thought":"hmm","action":"fly","params":{}}
        """
        XCTAssertThrowsError(try AgentAction.parse(from: json))
    }
}
```

**Step 2: Run tests to verify they fail**

Run: `swift test --filter AgentActionTests`
Expected: FAIL — tests not found (placeholder test file)

**Step 3: AgentAction already implemented** — verify tests pass

Run: `swift test --filter AgentActionTests`
Expected: All tests passed

**Step 4: Commit**

```bash
git add Tests/OpenComputerTests/AgentActionTests.swift
git commit -m "test: add AgentAction parsing tests"
```

---

### Task 4: UIElement model + serialization (TDD)

**Files:**
- Already created: `Sources/OpenComputerLib/UIElement.swift`
- Create: `Tests/OpenComputerTests/UIElementTests.swift`

**Step 1: Write failing tests**

```swift
// Tests/OpenComputerTests/UIElementTests.swift
import XCTest
@testable import OpenComputerLib

final class UIElementTests: XCTestCase {

    func testSerializeSingleElement() {
        let el = UIElement(index: 0, role: "AXButton", label: "Submit", value: nil, centerX: 450, centerY: 67, isEnabled: true)
        XCTAssertEqual(el.serialized, "[0] Button \"Submit\" center=(450,67) enabled")
    }

    func testSerializeTextFieldWithValue() {
        let el = UIElement(index: 1, role: "AXTextField", label: "Search", value: "hello", centerX: 300, centerY: 50, isEnabled: true)
        XCTAssertEqual(el.serialized, "[1] TextField \"Search\" value=\"hello\" center=(300,50) enabled")
    }

    func testSerializeDisabledElement() {
        let el = UIElement(index: 2, role: "AXButton", label: "Save", value: nil, centerX: 100, centerY: 200, isEnabled: false)
        XCTAssertEqual(el.serialized, "[2] Button \"Save\" center=(100,200) disabled")
    }

    func testSerializeNoLabel() {
        let el = UIElement(index: 3, role: "AXStaticText", label: nil, value: "Hello World", centerX: 50, centerY: 80, isEnabled: true)
        XCTAssertEqual(el.serialized, "[3] StaticText value=\"Hello World\" center=(50,80) enabled")
    }

    func testSerializeMultipleElements() {
        let elements = [
            UIElement(index: 0, role: "AXButton", label: "OK", value: nil, centerX: 100, centerY: 50, isEnabled: true),
            UIElement(index: 1, role: "AXButton", label: "Cancel", value: nil, centerX: 200, centerY: 50, isEnabled: true),
        ]
        let expected = "[0] Button \"OK\" center=(100,50) enabled\n[1] Button \"Cancel\" center=(200,50) enabled"
        XCTAssertEqual(UIElement.serializeAll(elements), expected)
    }

    func testRoleStripsAXPrefix() {
        let el = UIElement(index: 0, role: "AXMenuButton", label: "File", value: nil, centerX: 50, centerY: 10, isEnabled: true)
        XCTAssertEqual(el.serialized, "[0] MenuButton \"File\" center=(50,10) enabled")
    }
}
```

**Step 2: Run tests**

Run: `swift test --filter UIElementTests`
Expected: All tests passed

**Step 3: Commit**

```bash
git add Tests/OpenComputerTests/UIElementTests.swift
git commit -m "test: add UIElement serialization tests"
```

---

### Task 5: AgentPrompt tests (TDD)

**Files:**
- Already created: `Sources/OpenComputerLib/AgentPrompt.swift`
- Create: `Tests/OpenComputerTests/AgentPromptTests.swift`

**Step 1: Write tests**

```swift
// Tests/OpenComputerTests/AgentPromptTests.swift
import XCTest
@testable import OpenComputerLib

final class AgentPromptTests: XCTestCase {

    func testSystemPromptContainsActionTypes() {
        let prompt = AgentPrompt.system
        XCTAssertTrue(prompt.contains("click"))
        XCTAssertTrue(prompt.contains("type"))
        XCTAssertTrue(prompt.contains("keyCombo"))
        XCTAssertTrue(prompt.contains("openApp"))
        XCTAssertTrue(prompt.contains("done"))
        XCTAssertTrue(prompt.contains("error"))
    }

    func testBuildUserMessageIncludesTaskAndElements() {
        let elements = [
            UIElement(index: 0, role: "AXButton", label: "OK", value: nil, centerX: 100, centerY: 50, isEnabled: true)
        ]
        let msg = AgentPrompt.userMessage(task: "Click OK", elements: elements)
        XCTAssertTrue(msg.contains("Click OK"))
        XCTAssertTrue(msg.contains("[0] Button \"OK\""))
    }

    func testBuildUserMessageWithEmptyElements() {
        let msg = AgentPrompt.userMessage(task: "Open Safari", elements: [])
        XCTAssertTrue(msg.contains("Open Safari"))
        XCTAssertTrue(msg.contains("No UI elements"))
    }

    func testFollowUpMessageShowsUpdatedElements() {
        let elements = [
            UIElement(index: 0, role: "AXTextField", label: "URL", value: "google.com", centerX: 300, centerY: 50, isEnabled: true)
        ]
        let msg = AgentPrompt.followUpMessage(elements: elements)
        XCTAssertTrue(msg.contains("Action executed"))
        XCTAssertTrue(msg.contains("google.com"))
    }
}
```

**Step 2: Run tests**

Run: `swift test --filter AgentPromptTests`
Expected: All tests passed

**Step 3: Commit**

```bash
git add Tests/OpenComputerTests/AgentPromptTests.swift
git commit -m "test: add AgentPrompt message builder tests"
```

---

### Task 6: AccessibilityChecker + AccessibilityTreeReader

**Files:**
- Create: `Sources/OpenComputer/AccessibilityChecker.swift`
- Create: `Sources/OpenComputer/AccessibilityTreeReader.swift`

**Step 1: Implement AccessibilityChecker**

```swift
// Sources/OpenComputer/AccessibilityChecker.swift
import ApplicationServices

enum AccessibilityChecker {
    static func isTrusted(prompt: Bool = false) -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }
}
```

**Step 2: Implement AccessibilityTreeReader**

```swift
// Sources/OpenComputer/AccessibilityTreeReader.swift
import ApplicationServices
import OpenComputerLib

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
```

**Step 3: Verify build**

Run: `swift build`
Expected: BUILD SUCCEEDED

**Step 4: Commit**

```bash
git add Sources/OpenComputer/AccessibilityChecker.swift Sources/OpenComputer/AccessibilityTreeReader.swift
git commit -m "feat: add AccessibilityChecker and AccessibilityTreeReader"
```

---

### Task 7: ActionExecutor (mouse, keyboard, scroll via CGEvent)

**Files:**
- Create: `Sources/OpenComputer/ActionExecutor.swift`

**Step 1: Implement ActionExecutor**

```swift
// Sources/OpenComputer/ActionExecutor.swift
import AppKit
import CoreGraphics
import OpenComputerLib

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
            NSWorkspace.shared.launchApplication(name)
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
```

**Step 2: Verify build**

Run: `swift build`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add Sources/OpenComputer/ActionExecutor.swift
git commit -m "feat: add ActionExecutor for mouse, keyboard, scroll via CGEvent"
```

---

### Task 8: OpenAIService (multi-turn text chat)

**Files:**
- Create: `Sources/OpenComputer/OpenAIService.swift`

**Step 1: Implement OpenAIService**

```swift
// Sources/OpenComputer/OpenAIService.swift
import Foundation

enum OpenAIError: Error, LocalizedError {
    case noAPIKey
    case requestFailed(String)
    case invalidResponse
    case httpError(Int, String)

    var errorDescription: String? {
        switch self {
        case .noAPIKey: return "No API key configured"
        case .requestFailed(let msg): return "Request failed: \(msg)"
        case .invalidResponse: return "Invalid response from API"
        case .httpError(let code, let msg): return "HTTP \(code): \(msg)"
        }
    }
}

final class OpenAIService {
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = Config.apiTimeout
        self.session = URLSession(configuration: config)
    }

    func chat(messages: [[String: String]], model: String = "gpt-5") async throws -> String {
        guard let apiKey = Config.apiKey else {
            throw OpenAIError.noAPIKey
        }

        let url = URL(string: "https://api.openai.com/v1/chat/completions")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": model,
            "max_tokens": Config.maxTokens,
            "temperature": 0,
            "messages": messages
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw OpenAIError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            let errorBody = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw OpenAIError.httpError(httpResponse.statusCode, errorBody)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String
        else {
            throw OpenAIError.invalidResponse
        }

        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
```

**Step 2: Verify build**

Run: `swift build`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add Sources/OpenComputer/OpenAIService.swift
git commit -m "feat: add OpenAIService with multi-turn chat for agent loop"
```

---

### Task 9: NotificationManager

**Files:**
- Create: `Sources/OpenComputer/NotificationManager.swift`

**Step 1: Implement NotificationManager**

```swift
// Sources/OpenComputer/NotificationManager.swift
import UserNotifications

@MainActor
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    private override init() {
        super.init()
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().delegate = self
    }

    func requestPermission() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func send(body: String) {
        guard Bundle.main.bundleIdentifier != nil else {
            NSLog("[OpenComputer] %@", body)
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "OpenComputer"
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    func sendError(_ message: String) {
        send(body: "Error: \(message)")
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
```

**Step 2: Verify build**

Run: `swift build`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add Sources/OpenComputer/NotificationManager.swift
git commit -m "feat: add NotificationManager for user notifications"
```

---

### Task 10: AgentLoop (core orchestrator)

**Files:**
- Create: `Sources/OpenComputer/AgentLoop.swift`

**Step 1: Implement AgentLoop**

```swift
// Sources/OpenComputer/AgentLoop.swift
import AppKit
import OpenComputerLib

@MainActor
protocol AgentLoopDelegate: AnyObject {
    func agentLoop(_ loop: AgentLoop, didUpdateStatus status: String, step: Int)
    func agentLoop(_ loop: AgentLoop, didFinish summary: String)
    func agentLoop(_ loop: AgentLoop, didFail error: String)
}

@MainActor
final class AgentLoop {
    weak var delegate: AgentLoopDelegate?
    private let openAIService: OpenAIService
    private let maxSteps = 50
    private var task: Task<Void, Never>?
    private(set) var isRunning = false
    var shouldStop = false

    init(openAIService: OpenAIService) {
        self.openAIService = openAIService
    }

    func start(userTask: String) {
        guard !isRunning else { return }
        isRunning = true
        shouldStop = false

        task = Task { @MainActor in
            await run(userTask: userTask)
        }
    }

    func stop() {
        shouldStop = true
        task?.cancel()
    }

    private func run(userTask: String) async {
        var messages: [[String: String]] = [
            ["role": "system", "content": AgentPrompt.system]
        ]

        let initialElements = AccessibilityTreeReader.readFrontmostApp()
        messages.append(["role": "user", "content": AgentPrompt.userMessage(task: userTask, elements: initialElements)])

        for step in 1...maxSteps {
            guard !shouldStop, !Task.isCancelled else {
                delegate?.agentLoop(self, didFinish: "Stopped by user")
                isRunning = false
                return
            }

            delegate?.agentLoop(self, didUpdateStatus: "Thinking... (step \(step)/\(maxSteps))", step: step)

            let responseText: String
            do {
                responseText = try await openAIService.chat(messages: messages)
            } catch {
                delegate?.agentLoop(self, didFail: "API error: \(error.localizedDescription)")
                isRunning = false
                return
            }

            let action: AgentAction
            do {
                let cleaned = responseText
                    .replacingOccurrences(of: "```json", with: "")
                    .replacingOccurrences(of: "```", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                action = try AgentAction.parse(from: cleaned)
            } catch {
                delegate?.agentLoop(self, didFail: "Failed to parse action: \(responseText.prefix(200))")
                isRunning = false
                return
            }

            messages.append(["role": "assistant", "content": responseText])

            if action.action == .done {
                delegate?.agentLoop(self, didFinish: action.summary ?? "Task complete")
                isRunning = false
                return
            }
            if action.action == .error {
                delegate?.agentLoop(self, didFail: action.summary ?? "Agent encountered an error")
                isRunning = false
                return
            }

            delegate?.agentLoop(self, didUpdateStatus: action.thought, step: step)

            let currentElements = AccessibilityTreeReader.readFrontmostApp()
            ActionExecutor.execute(action, elements: currentElements)

            try? await Task.sleep(nanoseconds: 500_000_000) // 500ms settle

            guard !shouldStop, !Task.isCancelled else {
                delegate?.agentLoop(self, didFinish: "Stopped by user")
                isRunning = false
                return
            }

            let updatedElements = AccessibilityTreeReader.readFrontmostApp()
            messages.append(["role": "user", "content": AgentPrompt.followUpMessage(elements: updatedElements)])
        }

        delegate?.agentLoop(self, didFail: "Reached max steps (\(maxSteps))")
        isRunning = false
    }
}
```

**Step 2: Verify build**

Run: `swift build`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add Sources/OpenComputer/AgentLoop.swift
git commit -m "feat: add AgentLoop orchestrating AX read → GPT-5 → execute cycle"
```

---

### Task 11: SpacebarMonitor + HotkeyManager

**Files:**
- Create: `Sources/OpenComputer/SpacebarMonitor.swift`
- Create: `Sources/OpenComputer/HotkeyManager.swift`

**Step 1: Implement SpacebarMonitor**

```swift
// Sources/OpenComputer/SpacebarMonitor.swift
import AppKit

@MainActor
final class SpacebarMonitor {
    private var monitor: Any?
    var onSpacePressed: (() -> Void)?

    func start() {
        stop()
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 49 {
                MainActor.assumeIsolated {
                    self?.onSpacePressed?()
                }
            }
        }
    }

    func stop() {
        if let monitor = monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
```

**Step 2: Implement HotkeyManager**

```swift
// Sources/OpenComputer/HotkeyManager.swift
import AppKit

@MainActor
final class HotkeyManager {
    private var monitor: Any?
    var onHotkeyPressed: (() -> Void)?

    func start() {
        stop()
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags.contains(.command) && flags.contains(.shift) && event.keyCode == 49 {
                MainActor.assumeIsolated {
                    self?.onHotkeyPressed?()
                }
            }
        }
    }

    func stop() {
        if let monitor = monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
```

**Step 3: Verify build**

Run: `swift build`
Expected: BUILD SUCCEEDED

**Step 4: Commit**

```bash
git add Sources/OpenComputer/SpacebarMonitor.swift Sources/OpenComputer/HotkeyManager.swift
git commit -m "feat: add SpacebarMonitor and HotkeyManager"
```

---

### Task 12: InputPanel + StatusOverlay (floating UI)

**Files:**
- Create: `Sources/OpenComputer/InputPanel.swift`
- Create: `Sources/OpenComputer/StatusOverlay.swift`

**Step 1: Implement InputPanel**

```swift
// Sources/OpenComputer/InputPanel.swift
import AppKit

@MainActor
protocol InputPanelDelegate: AnyObject {
    func inputPanel(_ panel: InputPanel, didSubmitTask task: String)
}

@MainActor
final class InputPanel: NSObject, NSTextFieldDelegate {
    weak var delegate: InputPanelDelegate?
    private var panel: NSPanel?
    private var textField: NSTextField?
    var isVisible: Bool { panel?.isVisible ?? false }

    func toggle() {
        if isVisible { hide() } else { show() }
    }

    func show() {
        if panel == nil { createPanel() }
        panel?.center()
        panel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        textField?.stringValue = ""
        panel?.makeFirstResponder(textField)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func createPanel() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 60),
            styleMask: [.titled, .closable, .nonactivatingPanel, .hudWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "OpenComputer — What should I do?"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.hidesOnDeactivate = false

        let textField = NSTextField(frame: NSRect(x: 16, y: 16, width: 468, height: 28))
        textField.placeholderString = "Type your task and press Enter..."
        textField.font = .systemFont(ofSize: 16)
        textField.delegate = self
        textField.target = self
        textField.action = #selector(textFieldAction(_:))
        panel.contentView?.addSubview(textField)

        self.panel = panel
        self.textField = textField
    }

    @objc private func textFieldAction(_ sender: NSTextField) {
        let text = sender.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        hide()
        delegate?.inputPanel(self, didSubmitTask: text)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            hide()
            return true
        }
        return false
    }
}
```

**Step 2: Implement StatusOverlay**

```swift
// Sources/OpenComputer/StatusOverlay.swift
import AppKit

@MainActor
final class StatusOverlay {
    private var panel: NSPanel?
    private var statusLabel: NSTextField?
    private var stepLabel: NSTextField?

    func show() {
        if panel == nil { createPanel() }
        panel?.orderFront(nil)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    func update(status: String, step: Int, maxSteps: Int) {
        if panel == nil { createPanel() }
        panel?.orderFront(nil)
        statusLabel?.stringValue = status
        stepLabel?.stringValue = "Step \(step)/\(maxSteps) · Press Space to stop"
    }

    private func createPanel() {
        guard let screen = NSScreen.main else { return }
        let w: CGFloat = 400, h: CGFloat = 70, margin: CGFloat = 20
        let origin = NSPoint(x: screen.visibleFrame.maxX - w - margin, y: screen.visibleFrame.minY + margin)

        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: w, height: h)),
            styleMask: [.nonactivatingPanel, .hudWindow],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = NSColor.black.withAlphaComponent(0.8)

        let statusLabel = NSTextField(labelWithString: "Starting...")
        statusLabel.frame = NSRect(x: 12, y: 30, width: w - 24, height: 24)
        statusLabel.font = .systemFont(ofSize: 14, weight: .medium)
        statusLabel.textColor = .white
        statusLabel.lineBreakMode = .byTruncatingTail
        panel.contentView?.addSubview(statusLabel)

        let stepLabel = NSTextField(labelWithString: "Step 0/50 · Press Space to stop")
        stepLabel.frame = NSRect(x: 12, y: 8, width: w - 24, height: 18)
        stepLabel.font = .systemFont(ofSize: 11)
        stepLabel.textColor = .lightGray
        panel.contentView?.addSubview(stepLabel)

        self.panel = panel
        self.statusLabel = statusLabel
        self.stepLabel = stepLabel
    }
}
```

**Step 3: Verify build**

Run: `swift build`
Expected: BUILD SUCCEEDED

**Step 4: Commit**

```bash
git add Sources/OpenComputer/InputPanel.swift Sources/OpenComputer/StatusOverlay.swift
git commit -m "feat: add InputPanel and StatusOverlay floating windows"
```

---

### Task 13: MenuBarManager + AppState

**Files:**
- Create: `Sources/OpenComputer/MenuBarManager.swift`

**Step 1: Implement MenuBarManager**

```swift
// Sources/OpenComputer/MenuBarManager.swift
import AppKit

enum AppState {
    case idle
    case agentRunning
}

@MainActor
protocol MenuBarManagerDelegate: AnyObject {
    func menuBarManagerDidRequestOpenComputer(_ manager: MenuBarManager)
    func menuBarManagerDidRequestQuit(_ manager: MenuBarManager)
}

@MainActor
final class MenuBarManager: NSObject {
    weak var delegate: MenuBarManagerDelegate?
    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!

    private(set) var state: AppState = .idle {
        didSet { updateUI() }
    }

    func setup() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        let menu = NSMenu()

        statusMenuItem = NSMenuItem(title: "Status: Idle", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)
        menu.addItem(NSMenuItem.separator())

        let openItem = NSMenuItem(title: "Open Computer (Cmd+Shift+Space)", action: #selector(openComputer), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)
        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit OpenComputer", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        updateUI()
    }

    func setState(_ newState: AppState) {
        state = newState
    }

    private func updateUI() {
        guard let button = statusItem?.button else { return }
        let symbolName: String
        let statusText: String

        switch state {
        case .idle:
            symbolName = "desktopcomputer"
            statusText = "Status: Idle"
        case .agentRunning:
            symbolName = "play.circle"
            statusText = "Status: Agent Running..."
        }

        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "OpenComputer") {
            image.isTemplate = true
            button.image = image
        }
        statusMenuItem?.title = statusText
    }

    @objc private func openComputer() {
        delegate?.menuBarManagerDidRequestOpenComputer(self)
    }

    @objc private func quit() {
        delegate?.menuBarManagerDidRequestQuit(self)
    }
}
```

**Step 2: Verify build**

Run: `swift build`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add Sources/OpenComputer/MenuBarManager.swift
git commit -m "feat: add MenuBarManager with idle/agentRunning states"
```

---

### Task 14: AppDelegate — wire everything together

**Files:**
- Modify: `Sources/OpenComputer/main.swift`

**Step 1: Implement full AppDelegate**

```swift
// Sources/OpenComputer/main.swift
import AppKit

@MainActor
class AppDelegate: NSObject, NSApplicationDelegate, MenuBarManagerDelegate,
                   InputPanelDelegate, AgentLoopDelegate {

    private let menuBarManager = MenuBarManager()
    private let openAIService = OpenAIService()
    private lazy var agentLoop = AgentLoop(openAIService: openAIService)
    private let hotkeyManager = HotkeyManager()
    private let inputPanel = InputPanel()
    private let statusOverlay = StatusOverlay()
    private let spacebarMonitor = SpacebarMonitor()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSLog("[OpenComputer] Starting up...")
        NotificationManager.shared.requestPermission()

        menuBarManager.delegate = self
        menuBarManager.setup()

        inputPanel.delegate = self
        agentLoop.delegate = self

        hotkeyManager.onHotkeyPressed = { [weak self] in
            self?.handleHotkey()
        }
        hotkeyManager.start()

        spacebarMonitor.onSpacePressed = { [weak self] in
            guard let self = self, self.agentLoop.isRunning else { return }
            self.agentLoop.stop()
        }

        guard Config.apiKey != nil else {
            NotificationManager.shared.send(body: "No API key. Add OPENAI_API_KEY to ~/Library/Application Support/OpenComputer/.env")
            NSLog("[OpenComputer] No API key found.")
            return
        }

        NSLog("[OpenComputer] Ready. Press Cmd+Shift+Space to start.")
    }

    // MARK: - Hotkey

    private func handleHotkey() {
        if agentLoop.isRunning {
            agentLoop.stop()
        } else {
            inputPanel.toggle()
        }
    }

    // MARK: - MenuBarManagerDelegate

    func menuBarManagerDidRequestOpenComputer(_ manager: MenuBarManager) {
        handleHotkey()
    }

    func menuBarManagerDidRequestQuit(_ manager: MenuBarManager) {
        NSApplication.shared.terminate(nil)
    }

    // MARK: - InputPanelDelegate

    func inputPanel(_ panel: InputPanel, didSubmitTask task: String) {
        if !AccessibilityChecker.isTrusted(prompt: true) {
            NotificationManager.shared.send(body: "Enable Accessibility in System Settings → Privacy & Security")
            return
        }
        NSLog("[OpenComputer] Starting task: %@", task)
        menuBarManager.setState(.agentRunning)
        spacebarMonitor.start()
        agentLoop.start(userTask: task)
    }

    // MARK: - AgentLoopDelegate

    func agentLoop(_ loop: AgentLoop, didUpdateStatus status: String, step: Int) {
        statusOverlay.update(status: status, step: step, maxSteps: 50)
    }

    func agentLoop(_ loop: AgentLoop, didFinish summary: String) {
        spacebarMonitor.stop()
        statusOverlay.hide()
        menuBarManager.setState(.idle)
        NotificationManager.shared.send(body: "Done: \(summary)")
        NSLog("[OpenComputer] Finished: %@", summary)
    }

    func agentLoop(_ loop: AgentLoop, didFail error: String) {
        spacebarMonitor.stop()
        statusOverlay.hide()
        menuBarManager.setState(.idle)
        NotificationManager.shared.sendError(error)
        NSLog("[OpenComputer] Failed: %@", error)
    }
}

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.delegate = delegate
app.run()
```

**Step 2: Verify build**

Run: `swift build`
Expected: BUILD SUCCEEDED

**Step 3: Commit**

```bash
git add Sources/OpenComputer/main.swift
git commit -m "feat: wire AppDelegate with all components"
```

---

### Task 15: End-to-end manual test + bundle script

**Files:**
- Create: `scripts/bundle.sh`

**Step 1: Create bundle script**

```bash
#!/bin/bash
set -e
swift build -c release
APP="OpenComputer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/OpenComputer "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
codesign -s - "$APP"
echo "Built $APP"
```

**Step 2: Build and run**

Run: `swift build && .build/debug/OpenComputer`

**Step 3: Test full flow**

1. Menu bar icon appears (desktopcomputer icon)
2. Cmd+Shift+Space → input panel appears, Escape dismisses
3. Type "Open Finder" → agent runs, overlay visible
4. Spacebar stops agent mid-flow
5. Menu bar "Open Computer" item triggers the same flow

**Step 4: Fix any issues**

**Step 5: Commit + bundle**

```bash
chmod +x scripts/bundle.sh
git add scripts/bundle.sh
git commit -m "feat: add bundle script and polish after integration testing"
```
