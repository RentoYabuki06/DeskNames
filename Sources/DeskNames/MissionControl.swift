import AppKit
import DeskNamesCore

/// Select the same button a user would click in Mission Control. The Dock
/// handles window visibility, focus and animation, including on empty Spaces.
@MainActor
enum MissionControl {
    enum Failure: LocalizedError {
        case unavailable, changed, unconfirmed

        var errorDescription: String? {
            switch self {
            case .unavailable: "Mission Controlのデスクトップ一覧を取得できませんでした。"
            case .changed: "移動先を確認できませんでした。一覧からもう一度選んでください。"
            case .unconfirmed: "デスクトップの切り替えを確認できませんでした。"
            }
        }
    }

    private static let app = URL(fileURLWithPath: "/System/Applications/Mission Control.app")

    static func root(in dock: AXUIElement) -> AXUIElement? {
        child("mc", in: dock)
    }

    static func labels(in root: AXUIElement, layout: SpaceLayout,
                       names: DesktopNames) -> [MissionControlLabel] {
        guard let primaryHeight = NSScreen.screens.first?.frame.height else { return [] }
        return layout.displays.flatMap { display -> [MissionControlLabel] in
            guard let list = spaceList(in: root, displayID: display.id),
                  let strip = frame(of: list) else { return [] }
            let buttons = children(of: list)
            let frames = buttons.compactMap { frame(of: $0) }
            guard frames.count == buttons.count else { return [] }
            return display.labels(strip: strip, tiles: frames, primaryHeight: primaryHeight) {
                names[$0]
            }
        }
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        guard let raw = attribute(element, "AXFrame"), CFGetTypeID(raw) == AXValueGetTypeID()
        else { return nil }
        var frame = CGRect.zero
        guard AXValueGetValue(raw as! AXValue, .cgRect, &frame) else { return nil }
        return frame
    }

    static func openPermissionSettings() {
        // The SDK imports kAXTrustedCheckOptionPrompt as a mutable global in Swift 6.
        let prompt = "AXTrustedCheckOptionPrompt"
        if !AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func select(_ id: UUID, layout: () -> SpaceLayout?) async throws {
        guard let first = layout()?.target(for: id) else { throw Failure.changed }
        if first.isCurrent { return }
        guard AXIsProcessTrusted(),
              let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
                .first?.processIdentifier else { throw Failure.unavailable }

        let dock = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(dock, 0.25)
        let openedHere = root(in: dock) == nil
        if openedHere && !NSWorkspace.shared.open(app) { throw Failure.unavailable }

        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(1.5)
        var pressed = false
        defer {
            if openedHere && !pressed && root(in: dock) != nil {
                NSWorkspace.shared.open(app)
            }
        }

        // During the entry animation the buttons already exist and AXPress
        // returns success, but the Dock can silently discard that press.
        try await Task.sleep(for: .milliseconds(340))
        while clock.now < deadline {
            try await Task.sleep(for: .milliseconds(35))
            guard let root = root(in: dock) else { continue }
            guard let target = layout()?.target(for: id) else { throw Failure.changed }
            if target.isCurrent { return }
            guard let list = spaceList(in: root, displayID: target.displayID) else { continue }
            let buttons = children(of: list)
            // Match both the complete strip (including full-screen tiles)
            // and a second live UUID lookup before acting on this button.
            guard buttons.count == target.tileCount,
                  buttons.allSatisfy({ attribute($0, kAXRoleAttribute) as? String == kAXButtonRole }),
                  layout()?.target(for: id) == target else { continue }
            let button = buttons[target.tileIndex]
            guard AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
            else { throw Failure.unavailable }
            pressed = true
            break
        }
        guard pressed else { throw Failure.unavailable }

        let finish = clock.now + .seconds(2)
        while clock.now < finish {
            try await Task.sleep(for: .milliseconds(50))
            if layout()?.target(for: id)?.isCurrent == true { return }
        }
        throw Failure.unconfirmed
    }

    private static func spaceList(in root: AXUIElement, displayID: String) -> AXUIElement? {
        guard let screen = NSScreen.matching(displayID),
              let screenID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let display = children(of: root).first(where: {
                  attribute($0, kAXIdentifierAttribute) as? String == "mc.display" &&
                  attribute($0, "AXDisplayID") as? NSNumber == screenID
              }),
              let spaces = child("mc.spaces", in: display) else { return nil }
        return child("mc.spaces.list", in: spaces)
    }

    private static func child(_ identifier: String, in element: AXUIElement) -> AXUIElement? {
        children(of: element).first { attribute($0, kAXIdentifierAttribute) as? String == identifier }
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }
}
