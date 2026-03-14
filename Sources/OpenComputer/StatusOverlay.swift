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
