import AppKit

/// NSStatusBarButton tracking areas don't reliably get mouseEntered when the
/// menu bar is mirrored by macOS. Observe motion and use the visible item frame.
@MainActor
final class MenuBarHover: NSObject {
    private weak var button: NSStatusBarButton?
    private weak var popover: NSPopover?
    private var show: () -> Void = {}
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var pending: Task<Void, Never>?
    private var waitingForExit = false
    private(set) var previewing = false

    func start(button: NSStatusBarButton, popover: NSPopover, show: @escaping () -> Void) {
        self.button = button
        self.popover = popover
        self.show = show
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            self?.pointerMoved()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown]) {
            [weak self] event in
            if event.type == .mouseMoved {
                self?.pointerMoved()
            } else if let self, self.previewing, event.window === self.panel {
                self.pin()
                NSApp.activate()
                self.panel?.makeKey()
            }
            return event
        }
        if let window = button.window {
            NotificationCenter.default.addObserver(self, selector: #selector(pointerMoved),
                name: NSWindow.didMoveNotification, object: window)
        }
    }

    func stop() {
        pin()
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        NotificationCenter.default.removeObserver(self)
    }

    private var panel: NSWindow? { popover?.contentViewController?.view.window }

    private func overButton(_ point: CGPoint) -> Bool {
        guard let window = button?.window, window.isVisible else { return false }
        let rect = window.frame
        // The very top pixel reports the screen's maximum Y on macOS.
        return point.x >= rect.minX && point.x < rect.maxX &&
            point.y > rect.minY && point.y <= rect.maxY
    }

    private func overList(_ point: CGPoint) -> Bool {
        guard let panel else { return false }
        return panel.frame.insetBy(dx: 0, dy: -5).contains(point)
    }

    @objc private func pointerMoved() {
        guard let popover else { return }
        let point = NSEvent.mouseLocation
        let onButton = overButton(point)
        if !onButton { waitingForExit = false }
        if previewing {
            if onButton || overList(point) {
                cancelDelay()
            } else if pending == nil {
                // Tolerate a short gap between the status item and the list.
                pending = Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(240))
                    guard !Task.isCancelled, let self else { return }
                    self.pending = nil
                    let now = NSEvent.mouseLocation
                    if self.previewing && !self.overButton(now) && !self.overList(now) {
                        self.popover?.performClose(nil)
                    }
                }
            }
        } else if !onButton {
            cancelDelay()
        } else if pending == nil && !waitingForExit && !popover.isShown &&
                    UserDefaults.standard.bool(forKey: "openOnHover") {
            pending = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(200))
                guard !Task.isCancelled, let self else { return }
                self.pending = nil
                guard self.overButton(NSEvent.mouseLocation), NSEvent.pressedMouseButtons == 0,
                      self.popover?.isShown == false else { return }
                self.previewing = true
                self.show()
                if self.popover?.isShown != true { self.pin() }
            }
        }
    }

    private func cancelDelay() {
        pending?.cancel()
        pending = nil
    }

    /// Once the user clicks inside the popover, normal click-to-dismiss
    /// behavior takes over, so moving away cannot discard an edit.
    func pin() {
        cancelDelay()
        previewing = false
        waitingForExit = overButton(NSEvent.mouseLocation)
    }
}
