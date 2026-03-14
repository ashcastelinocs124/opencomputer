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
