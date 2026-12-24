import AppKit
import DeskNamesCore
import SwiftUI

@MainActor
final class MissionControlOverlay: NSObject, ObservableObject {
    private let model: DeskModel
    private let defaults: UserDefaults
    private var observer: AXObserver?
    private var dock: AXUIElement?
    private var dockPID: pid_t?
    private var tracking: Task<Void, Never>?
    private var healthCheck: Timer?
    private var panels: [UUID: LabelPanel] = [:]

    @Published private(set) var trusted = false
    @Published var enabled: Bool {
        didSet {
            defaults.set(enabled, forKey: "showMissionControlNames")
            start()
        }
    }

    init(model: DeskModel, defaults: UserDefaults = .standard) {
        self.model = model
        self.defaults = defaults
        enabled = defaults.object(forKey: "showMissionControlNames") as? Bool ?? true
        super.init()
    }

    func start() {
        healthCheck?.invalidate()
        guard enabled else { disconnect(); return }
        checkDock()
        // Recover from a relaunched Dock, a missed notification or a change
        // to the Accessibility grant without continually scanning the strip.
        healthCheck = Timer.scheduledTimer(timeInterval: 2, target: self,
                                            selector: #selector(checkDock), userInfo: nil, repeats: true)
        healthCheck?.tolerance = 0.3
    }

    @objc private func checkDock() {
        let access = AXIsProcessTrusted()
        if trusted != access { trusted = access }
        guard access, let pid = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.dock").first?.processIdentifier else {
            disconnect()
            return
        }
        if dockPID != pid || observer == nil {
            disconnect()
            dockPID = pid
            let application = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(application, 0.15)
            dock = application
            observe(application, pid: pid)
        }
        if let dock, tracking == nil, MissionControl.root(in: dock) != nil {
            track()
        }
    }

    private func observe(_ application: AXUIElement, pid: pid_t) {
        var created: AXObserver?
        // The source is registered on the main run loop. The delegate owns
        // this controller for the entire lifetime of the observer.
        let result = AXObserverCreate(pid, { _, _, _, context in
            guard let context else { return }
            MainActor.assumeIsolated {
                let controller = Unmanaged<MissionControlOverlay>.fromOpaque(context).takeUnretainedValue()
                controller.track()
            }
        }, &created)
        guard result == .success, let created else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard AXObserverAddNotification(created, application, "AXExposeShowAllWindows" as CFString,
                                        context) == .success else { return }
        AXObserverAddNotification(created, application, "AXExposeExit" as CFString, context)
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        observer = created
    }

    private func disconnect() {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        dock = nil
        dockPID = nil
        tracking?.cancel()
        tracking = nil
        render([])
    }

    private func track() {
        guard enabled, let dock, tracking == nil else { return }
        tracking = Task { @MainActor [weak self] in
            var misses = 0
            while !Task.isCancelled, let self {
                if let root = MissionControl.root(in: dock) {
                    misses = 0
                    // During a drag the Dock can expose a provisional order.
                    // Wait for the committed order before mapping UUIDs again.
                    if NSEvent.pressedMouseButtons & 1 != 0 {
                        self.render([])
                    } else {
                        self.model.refresh()
                        let labels = self.model.layout.map {
                            MissionControl.labels(in: root, layout: $0, names: self.model.names)
                        } ?? []
                        self.render(labels)
                    }
                } else {
                    self.render([])
                    misses += 1
                    if misses >= 4 {
                        self.tracking = nil
                        return
                    }
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func render(_ labels: [MissionControlLabel]) {
        let visible = Set(labels.map(\.id))
        for id in panels.keys where !visible.contains(id) {
            panels.removeValue(forKey: id)?.orderOut(nil)
        }
        for label in labels {
            let panel = panels[label.id] ?? LabelPanel()
            panels[label.id] = panel
            panel.show(label)
        }
    }
}

private final class LabelPanel: NSPanel {
    private var previous: MissionControlLabel?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        hasShadow = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(_ label: MissionControlLabel) {
        guard previous != label || !isVisible else { return }
        if previous?.name != label.name || previous?.isCurrent != label.isCurrent ||
           previous?.frame.size != label.frame.size {
            let host = NSHostingView(rootView: Caption(label: label))
            host.sizingOptions = []
            contentView = host
        }
        previous = label
        setFrame(label.frame, display: true)
        if !isVisible { orderFrontRegardless() }
    }
}

private struct Caption: View {
    let label: MissionControlLabel

    var body: some View {
        let tint = label.name.tint.color
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let titleWidth = (label.name.title as NSString).size(withAttributes: [.font: font]).width
        let tight = label.frame.width < 110 && titleWidth + 30 > label.frame.width
        HStack(spacing: 6) {
            if !tight {
                Circle().fill(tint).frame(width: 8, height: 8)
            }
            Text(label.name.title)
                .font(Font(font))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(tight ? 0.82 : 1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, tight ? 5 : 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(tint.opacity(label.isCurrent ? 0.24 : 0.12), in: RoundedRectangle(cornerRadius: 8))
        .background(Color(white: 0.12), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8)
            .strokeBorder(label.isCurrent || tight ? tint : .white.opacity(0.2),
                          lineWidth: label.isCurrent ? 2 : 1))
    }
}
