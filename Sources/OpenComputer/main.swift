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
