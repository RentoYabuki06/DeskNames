import AppKit
import SwiftUI
import DeskNamesCore

@main
@MainActor
enum DeskNamesApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model = DeskModel()
    private lazy var overlay = MissionControlOverlay(model: model)
    private let banner = SwitchBanner()
    private let popover = NSPopover()
    private let hover = MenuBarHover()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var delayedRefresh: Task<Void, Never>?
    private var timer: Timer?
    private var isSwitching = false
    private var listAnchor: NSPoint?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["showOnSwitch": true, "openOnHover": true])
        installEditMenu()
        popover.behavior = .transient
        popover.delegate = self
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        item.button?.image = NSImage(systemSymbolName: "rectangle.on.rectangle",
                                     accessibilityDescription: "DeskNames")
        item.button?.imagePosition = .imageLeading
        item.button?.imageHugsTitle = true
        model.onChange = { [weak self] previous, current in
            self?.update(previous: previous, current: current)
        }
        update(previous: nil, current: nil)
        model.refresh()
        overlay.start()
        if let button = item.button {
            hover.start(button: button, popover: popover) { [weak self] in
                guard let self, !self.isSwitching else { return }
                self.showPopover(preview: true)
            }
        }

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(workspaceChanged), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(workspaceChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        hover.stop()
    }

    private func updatePolling() {
        // Reordering alone may not emit a space change notification. Keep the
        // list live while open, and track menu bar focus on multiple screens.
        let needsPolling = popover.isShown || NSScreen.screens.count > 1 ||
            model.layout?.activeDisplay == nil || model.layout?.activeDisplay?.current == .unknown
        guard needsPolling else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(timeInterval: 1, target: self,
                                     selector: #selector(poll), userInfo: nil, repeats: true)
        timer?.tolerance = 0.25
    }

    @objc private func workspaceChanged(_ notification: Notification) {
        model.refresh()
        updatePolling()
        delayedRefresh?.cancel()
        delayedRefresh = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { self?.model.refresh() }
        }
    }

    @objc private func poll(_ timer: Timer) { model.refresh() }

    private func update(previous: SpaceLayout?, current: SpaceLayout?) {
        updatePolling()
        let display = current?.activeDisplay
        let name = display?.currentID.flatMap { model.names[$0] }
        let title = name?.title ?? (display?.current == .fullScreen ? "フルスクリーン" : "DeskNames")
        let button = item.button
        button?.title = " " + abbreviated(title)
        button?.setAccessibilityLabel("DeskNames、\(title)")

        guard previous?.activeDisplay?.current != display?.current ||
              previous?.activeDisplay?.id != display?.id else { return }
        banner.hide()
        guard let display, let old = previous?.displays.first(where: { $0.id == display.id }),
              old.current != display.current, let name, !popover.isShown,
              UserDefaults.standard.bool(forKey: "showOnSwitch"),
              let screen = NSScreen.matching(display.id) ?? NSScreen.main else { return }
        banner.show(name, on: screen)
    }

    private func abbreviated(_ title: String) -> String {
        let font = NSFont.menuBarFont(ofSize: 0)
        var short = ""
        for character in title {
            let next = short + String(character)
            if (next as NSString).size(withAttributes: [.font: font]).width > 132 {
                return short + "…"
            }
            short = next
        }
        return short
    }

    @objc private func togglePopover() {
        let wasPreview = hover.previewing
        hover.pin()
        if wasPreview && popover.isShown {
            NSApp.activate()
            popover.contentViewController?.view.window?.makeKey()
        } else if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    private func selectDesktop(_ id: UUID) {
        guard !isSwitching else { return }
        model.refresh()
        guard let target = model.layout?.target(for: id) else {
            model.warning = MissionControl.Failure.changed.localizedDescription
            return
        }
        if target.isCurrent {
            popover.performClose(nil)
            return
        }
        guard AXIsProcessTrusted() else {
            model.needsAccessibility = true
            return
        }

        isSwitching = true
        popover.close()
        Task { @MainActor in
            defer { self.isSwitching = false }
            do {
                try await self.model.navigate(to: id)
            } catch {
                self.model.warning = error.localizedDescription
                if !self.popover.isShown { self.showPopover() }
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !popover.isShown { showPopover() }
        return true
    }

    private func showPopover(preview: Bool = false) {
        guard let button = item.button else { return }
        model.refresh()
        banner.hide()
        let height = button.window?.screen?.visibleFrame.height ?? 700
        let view = PopoverView(model: model, overlay: overlay,
                               maxListHeight: min(520, max(150, height - 290))) {
            [weak self] id in self?.selectDesktop(id)
        }
        let host = NSHostingController(rootView: view)
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.animates = !preview
        if !preview { NSApp.activate() }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        if let window = host.view.window {
            if !preview { window.makeKey() }
            listAnchor = NSPoint(x: window.frame.minX, y: window.frame.maxY)
            NotificationCenter.default.addObserver(self, selector: #selector(keepListPosition),
                name: NSWindow.didMoveNotification, object: window)
        }
        updatePolling()
    }

    // When an auto-hiding menu bar retracts, the status item moves offscreen.
    // Resizing the editor can otherwise move the popover to the screen edge.
    @objc private func keepListPosition(_ notification: Notification) {
        guard let anchor = listAnchor, let window = notification.object as? NSWindow,
              let bar = item.button?.window, let screen = window.screen,
              !screen.frame.intersects(bar.frame), screen.frame.contains(anchor),
              abs(window.frame.minX - anchor.x) > 1 else { return }
        window.setFrameTopLeftPoint(anchor)
    }

    func popoverDidClose(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didMoveNotification, object: nil)
        listAnchor = nil
        hover.pin()
        model.editingID = nil
        model.warning = nil
        model.needsAccessibility = false
        updatePolling()
    }

    // Accessory apps don't get the standard text editing menu automatically.
    private func installEditMenu() {
        let menu = NSMenu()
        let edit = NSMenu(title: "編集")
        let editItem = NSMenuItem()
        editItem.submenu = edit
        menu.addItem(editItem)
        edit.addItem(withTitle: "元に戻す", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "やり直す", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(withTitle: "カット", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "コピー", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "ペースト", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "すべてを選択", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = menu
    }
}
