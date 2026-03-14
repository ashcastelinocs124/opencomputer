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
