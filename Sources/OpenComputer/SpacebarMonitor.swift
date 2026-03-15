import AppKit

@MainActor
final class SpacebarMonitor {
    private var monitor: Any?
    var onSpacePressed: (() -> Void)?

    private var tapCount = 0
    private var lastTapTime: TimeInterval = 0
    private let requiredTaps = 3
    private let maxInterval: TimeInterval = 0.6 // all 3 taps must happen within 600ms

    func start() {
        stop()
        tapCount = 0
        lastTapTime = 0
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 49 {
                MainActor.assumeIsolated {
                    self?.handleSpaceTap()
                }
            }
        }
    }

    func stop() {
        if let monitor = monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        tapCount = 0
    }

    private func handleSpaceTap() {
        let now = ProcessInfo.processInfo.systemUptime

        if now - lastTapTime > maxInterval {
            // Too slow — reset count
            tapCount = 1
        } else {
            tapCount += 1
        }
        lastTapTime = now

        if tapCount >= requiredTaps {
            tapCount = 0
            onSpacePressed?()
        }
    }
}
