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
