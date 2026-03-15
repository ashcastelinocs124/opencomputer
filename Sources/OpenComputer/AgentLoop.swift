import AppKit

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
    private var currentProfile: AppProfile?
    private var anyPathsStale = false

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
        var previousElementsText: String? = nil

        NSLog("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")
        NSLog("🚀 TASK: %@", userTask)
        NSLog("━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━")

        // --- Profile loading ---
        anyPathsStale = false
        let frontApp = NSWorkspace.shared.frontmostApplication
        let bundleID = frontApp?.bundleIdentifier ?? "unknown"

        if let cached = AppProfile.load(bundleID: bundleID) {
            NSLog("📋 Loaded profile for %@", bundleID)
            currentProfile = cached
        } else {
            NSLog("🔍 First encounter with %@ — mapping tree...", bundleID)
            if let mapped = await ProfileMapper.mapApp(openAIService: openAIService) {
                mapped.save()
                NSLog("💾 Saved profile for %@ (%d high, %d low paths)",
                      bundleID, mapped.highPriorityPaths.count, mapped.lowPriorityPaths.count)
                currentProfile = mapped
            } else {
                NSLog("⚠️ Failed to map %@ — using default walk", bundleID)
                currentProfile = nil
            }
        }

        let initialElements = readUI()
        NSLog("👁️  Initial UI: %d elements", initialElements.count)
        for el in initialElements {
            NSLog("   %@", el.serialized)
        }
        messages.append(["role": "user", "content": AgentPrompt.userMessage(task: userTask, elements: initialElements)])

        for step in 1...maxSteps {
            guard !shouldStop, !Task.isCancelled else {
                NSLog("⏹️  Stopped by user at step %d", step)
                delegate?.agentLoop(self, didFinish: "Stopped by user")
                triggerRemapIfNeeded(bundleID: bundleID)
                isRunning = false
                return
            }

            // Model selection: GPT-5 for step 1 and when stuck, GPT-4o otherwise
            // Compare last step's post-action UI with the pre-action UI we sent to GPT
            let uiUnchanged = step > 1 && previousElementsText != nil &&
                previousElementsText == UIElement.serializeAll(readUI())
            let model: String
            if step == 1 || uiUnchanged {
                model = Config.heavyModel
            } else {
                model = Config.lightModel
            }

            NSLog("──────────────────────────────────────────────────")
            NSLog("⏳ Step %d/%d — Calling %@ %@", step, maxSteps, model, uiUnchanged ? "(UI unchanged → escalated)" : "")

            delegate?.agentLoop(self, didUpdateStatus: "Thinking... (step \(step)/\(maxSteps))", step: step)

            let responseText: String
            do {
                responseText = try await openAIService.chat(messages: messages, model: model)
            } catch {
                NSLog("❌ API error: %@", error.localizedDescription)
                delegate?.agentLoop(self, didFail: "API error: \(error.localizedDescription)")
                triggerRemapIfNeeded(bundleID: bundleID)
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
                NSLog("❌ Parse error: %@", String(responseText.prefix(200)))
                delegate?.agentLoop(self, didFail: "Failed to parse action: \(responseText.prefix(200))")
                triggerRemapIfNeeded(bundleID: bundleID)
                isRunning = false
                return
            }

            NSLog("💭 Thought: %@", action.thought)
            NSLog("🎯 Action: %@", actionDescription(action))

            messages.append(["role": "assistant", "content": responseText])

            if action.action == .done {
                NSLog("✅ Done: %@", action.summary ?? "Task complete")
                delegate?.agentLoop(self, didFinish: action.summary ?? "Task complete")
                triggerRemapIfNeeded(bundleID: bundleID)
                isRunning = false
                return
            }
            if action.action == .error {
                NSLog("❌ Agent error: %@", action.summary ?? "Unknown error")
                delegate?.agentLoop(self, didFail: action.summary ?? "Agent encountered an error")
                triggerRemapIfNeeded(bundleID: bundleID)
                isRunning = false
                return
            }

            delegate?.agentLoop(self, didUpdateStatus: action.thought, step: step)

            let currentElements = readUI()
            ActionExecutor.execute(action, elements: currentElements)

            try? await Task.sleep(nanoseconds: 500_000_000) // 500ms settle

            guard !shouldStop, !Task.isCancelled else {
                NSLog("⏹️  Stopped by user at step %d", step)
                delegate?.agentLoop(self, didFinish: "Stopped by user")
                triggerRemapIfNeeded(bundleID: bundleID)
                isRunning = false
                return
            }

            let updatedElements = readUI()
            previousElementsText = UIElement.serializeAll(updatedElements)
            NSLog("👁️  Updated UI: %d elements", updatedElements.count)
            for el in updatedElements {
                NSLog("   %@", el.serialized)
            }
            messages.append(["role": "user", "content": AgentPrompt.followUpMessage(task: userTask, elements: updatedElements)])
        }

        NSLog("❌ Reached max steps (%d)", maxSteps)
        delegate?.agentLoop(self, didFail: "Reached max steps (\(maxSteps))")
        triggerRemapIfNeeded(bundleID: bundleID)
        isRunning = false
    }

    private func readUI() -> [UIElement] {
        if let profile = currentProfile {
            let (elements, stale) = AccessibilityTreeReader.readFrontmostApp(profile: profile)
            if stale { anyPathsStale = true }
            return elements
        } else {
            return AccessibilityTreeReader.readFrontmostApp()
        }
    }

    private func triggerRemapIfNeeded(bundleID: String) {
        guard anyPathsStale else { return }
        NSLog("🔄 Profile has stale entries — re-mapping %@ in background", bundleID)
        let service = self.openAIService
        Task.detached { @MainActor in
            if let remapped = await ProfileMapper.mapApp(openAIService: service) {
                remapped.save()
                NSLog("💾 Updated profile for %@", remapped.bundleID)
            }
        }
    }

    private func actionDescription(_ action: AgentAction) -> String {
        switch action.action {
        case .click:
            return "click element[\(action.elementIndex ?? -1)]"
        case .doubleClick:
            return "doubleClick element[\(action.elementIndex ?? -1)]"
        case .type:
            return "type \"\(action.text ?? "")\""
        case .keyCombo:
            return "keyCombo [\(action.keys?.joined(separator: "+") ?? "")]"
        case .scroll:
            return "scroll \(action.scrollDirection ?? "down") \(action.scrollAmount ?? 3)"
        case .openApp:
            return "openApp \"\(action.appName ?? "")\""
        case .done:
            return "done"
        case .error:
            return "error"
        }
    }
}
