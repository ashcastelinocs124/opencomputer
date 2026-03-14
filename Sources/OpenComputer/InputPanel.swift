import AppKit

/// Borderless panels can't become key by default — override to allow typing.
class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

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
        let panelWidth: CGFloat = 600
        let panelHeight: CGFloat = 52

        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: panelHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = false
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true

        // Rounded content view
        let contentView = NSView(frame: NSRect(x: 0, y: 0, width: panelWidth, height: panelHeight))
        contentView.wantsLayer = true
        contentView.layer?.cornerRadius = 20
        contentView.layer?.masksToBounds = true
        panel.contentView = contentView

        // Vibrancy / dark translucent background
        let visualEffect = NSVisualEffectView(frame: contentView.bounds)
        visualEffect.autoresizingMask = [.width, .height]
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 20
        visualEffect.layer?.masksToBounds = true
        contentView.addSubview(visualEffect)

        // Search icon
        let iconSize: CGFloat = 20
        let iconView = NSImageView(frame: NSRect(x: 16, y: (panelHeight - iconSize) / 2, width: iconSize, height: iconSize))
        if let img = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "Search") {
            let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .medium)
            iconView.image = img.withSymbolConfiguration(config)
            iconView.contentTintColor = .secondaryLabelColor
        }
        contentView.addSubview(iconView)

        // Text field — borderless, transparent
        let fieldX: CGFloat = 44
        let fieldWidth: CGFloat = panelWidth - fieldX - 16
        let textField = NSTextField(frame: NSRect(x: fieldX, y: (panelHeight - 28) / 2, width: fieldWidth, height: 28))
        textField.placeholderString = "What should I do?"
        textField.font = .systemFont(ofSize: 20, weight: .light)
        textField.textColor = .white
        textField.backgroundColor = .clear
        textField.isBordered = false
        textField.focusRingType = .none
        textField.drawsBackground = false
        textField.delegate = self
        textField.target = self
        textField.action = #selector(textFieldAction(_:))
        // Style the placeholder
        textField.placeholderAttributedString = NSAttributedString(
            string: "What should I do?",
            attributes: [
                .foregroundColor: NSColor.white.withAlphaComponent(0.4),
                .font: NSFont.systemFont(ofSize: 20, weight: .light)
            ]
        )
        contentView.addSubview(textField)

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
