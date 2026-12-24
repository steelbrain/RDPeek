import AppKit

/// Frame placement for a session window, kept off the window controller so
/// it can be unit-tested without building the session stack.
enum SessionWindowPlacement {
    /// `fillsScreen` is false for a PC that opens a program: its windows
    /// take the place of this one.
    @MainActor
    static func applyInitialFrame(to window: NSWindow, preferredScreen: NSScreen?, fillsScreen: Bool) {
        applyInitialFrame(
            to: window,
            visibleFrame: (preferredScreen ?? NSScreen.main)?.visibleFrame,
            fillsScreen: fillsScreen
        )
    }

    @MainActor
    static func applyInitialFrame(to window: NSWindow, visibleFrame: NSRect?, fillsScreen: Bool = true) {
        guard let visibleFrame else {
            window.setContentSize(NSSize(width: 1280, height: 820))
            window.center()
            return
        }

        window.setFrame(
            fillsScreen
                ? visibleFrame
                : visibleFrame.insetBy(dx: visibleFrame.width / 6, dy: visibleFrame.height / 6),
            display: false
        )
    }
}

/// Decides when the session window's initial frame is re-asserted: on the
/// first show only, because the first layout pass can shrink the window to
/// the overlay content's fitting size. Later shows refocus an existing
/// session and must preserve the frame the user chose (resizing also churns
/// the remote resolution).
struct SessionWindowFirstShowGuard {
    private var hasShownWindow = false

    /// True on the first call only.
    mutating func claimFirstShow() -> Bool {
        guard hasShownWindow == false else {
            return false
        }
        hasShownWindow = true
        return true
    }
}
