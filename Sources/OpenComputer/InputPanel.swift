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
