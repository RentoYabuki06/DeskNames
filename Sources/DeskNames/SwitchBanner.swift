import SwiftUI
import DeskNamesCore

/// A click-through panel. Never activate the app or take keyboard focus on a switch.
@MainActor
final class SwitchBanner {
    private let panel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.ignoresMouseEvents = true
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        return panel
    }()

    private var dismissal: Task<Void, Never>?

    func hide() {
        dismissal?.cancel()
        panel.orderOut(nil)
    }

    func show(_ name: DesktopName, on screen: NSScreen) {
        hide()
        let content = NSHostingView(rootView:
            HStack(spacing: 10) {
                Circle().fill(name.tint.color).frame(width: 11, height: 11)
                Text(name.title)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.horizontal, 21).padding(.vertical, 13)
            .frame(maxWidth: min(540, screen.visibleFrame.width * 0.75))
            .fixedSize()
            .background(.black.opacity(0.8), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.18)))
            .shadow(color: .black.opacity(0.16), radius: 7, y: 3)
            .padding(12)
        )
        let size = content.fittingSize
        let area = screen.visibleFrame
        panel.contentView = content
        panel.setFrame(NSRect(x: area.midX - size.width / 2, y: area.maxY - size.height - 26,
                              width: size.width, height: size.height).integral, display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        dismissal = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.15))
            guard !Task.isCancelled, let self else { return }
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                await NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.15
                    self.panel.animator().alphaValue = 0
                }
            }
            if !Task.isCancelled { self.panel.orderOut(nil) }
        }
    }
}
