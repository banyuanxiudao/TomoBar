import AppKit
import SwiftUI

@MainActor
final class BreakReminder {
    private var panel: BreakReminderPanel?
    private var dismissTimer: Timer?
    private var onDismiss: (() -> Void)?

    func show(titleKey: String = "BreakReminder.title", onDismiss: (() -> Void)? = nil) {
        dismiss(performCompletion: false)
        let mouseLocation = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) })
                ?? NSScreen.main ?? NSScreen.screens.first else {
            onDismiss?()
            return
        }
        self.onDismiss = onDismiss

        let contentView = NSHostingView(rootView: BreakReminderView(titleKey: titleKey))
        let size = contentView.fittingSize
        let width = ceil(size.width)
        let height = ceil(size.height)
        let visible = screen.visibleFrame
        let frame = NSRect(x: visible.midX - width / 2, y: visible.midY - height / 2, width: width, height: height)
        let panel = BreakReminderPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                       backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.level = .floating
        panel.onClick = { [weak self] in self?.dismiss() }
        panel.contentView = contentView
        panel.setFrame(frame, display: false)
        self.panel = panel
        panel.orderFrontRegardless()

        let timer = Timer(timeInterval: 5, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismiss() }
        }
        dismissTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func dismiss(performCompletion: Bool = true) {
        dismissTimer?.invalidate()
        dismissTimer = nil
        panel?.orderOut(nil)
        panel = nil
        let completion = onDismiss
        onDismiss = nil
        if performCompletion {
            completion?()
        }
    }
}

private final class BreakReminderPanel: NSPanel {
    var onClick: (() -> Void)?

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            onClick?()
        default:
            super.sendEvent(event)
        }
    }
}

struct BreakReminderView: View {
    var titleKey = "BreakReminder.title"

    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSImage(named: "Tomo") ?? NSImage())
                .resizable()
                .scaledToFit()
                .frame(width: 100, height: 100)
                .accessibilityHidden(true)
            Text(NSLocalizedString(titleKey, comment: "Countdown reminder title"))
                .font(.system(size: 36, weight: .bold))
                .foregroundColor(.green)
                .multilineTextAlignment(.center)
        }
        .fixedSize()
    }
}
