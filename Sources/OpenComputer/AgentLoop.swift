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
            messages.append(["role": "user", "content": AgentPrompt.followUpMessage(task: userTask, elements: updatedElements)])
        }

        delegate?.agentLoop(self, didFail: "Reached max steps (\(maxSteps))")
        isRunning = false
    }
}
