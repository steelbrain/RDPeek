import AppKit
import Combine
import SwiftUI

/// Shows a session's toasts at the bottom of the screen while its window is
/// away for a program's windows. Takes neither events nor the keyboard, and
/// goes once the toast has.
@MainActor
final class SessionToastPanel: NSPanel {
    private static let size = NSSize(width: 640, height: 110)
    private var toastSubscription: AnyCancellable?

    init(model: SessionHUDModel) {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isReleasedWhenClosed = false
        level = .floating
        collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        isExcludedFromWindowsMenu = true
        ignoresMouseEvents = true
        hidesOnDeactivate = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: SessionToastRoot(model: model, isOverDesktop: true))
        host.sizingOptions = []
        // Not the content view itself: as that, it can shrink the panel to
        // the toast, which then shows off the screen's center.
        let container = NSView(frame: NSRect(origin: .zero, size: Self.size))
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        container.addSubview(host)
        contentView = container
        toastSubscription = model.$toast
            // After the toast's own way out.
            .debounce(for: .seconds(0.4), scheduler: DispatchQueue.main)
            .sink { [weak self] toast in
                MainActor.assumeIsolated {
                    if toast == nil {
                        self?.orderOut(nil)
                    }
                }
            }
    }

    override var canBecomeKey: Bool {
        false
    }

    func show(on screen: NSScreen) {
        let area = screen.visibleFrame
        setFrame(
            NSRect(origin: NSPoint(x: area.midX - Self.size.width / 2, y: area.minY), size: Self.size),
            display: true
        )
        orderFrontRegardless()
    }
}
