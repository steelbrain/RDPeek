import AppKit
import XCTest

@MainActor
final class SessionWindowPlacementTests: XCTestCase {
    // MARK: - Initial frame placement

    func testApplyInitialFrameFillsVisibleFrame() {
        let window = TestWindow()
        let visibleFrame = NSRect(x: 10, y: 20, width: 1600, height: 1000)

        SessionWindowPlacement.applyInitialFrame(to: window, visibleFrame: visibleFrame)

        XCTAssertEqual(window.frame, visibleFrame)
    }

    func testAPCThatOpensAProgramGetsASmallerWindow() {
        let window = TestWindow()
        let visibleFrame = NSRect(x: 0, y: 0, width: 1200, height: 900)

        SessionWindowPlacement.applyInitialFrame(to: window, visibleFrame: visibleFrame, fillsScreen: false)

        XCTAssertEqual(window.frame, NSRect(x: 200, y: 150, width: 800, height: 600))
    }

    func testApplyInitialFrameFallsBackToDefaultSizeWithoutScreen() {
        let window = TestWindow()

        SessionWindowPlacement.applyInitialFrame(to: window, visibleFrame: nil)

        XCTAssertEqual(
            window.contentRect(forFrameRect: window.frame).size,
            NSSize(width: 1280, height: 820)
        )
    }

    // MARK: - First-show guard

    func testFirstShowGuardClaimsExactlyOnce() {
        var showGuard = SessionWindowFirstShowGuard()
        XCTAssertTrue(showGuard.claimFirstShow())
        XCTAssertFalse(showGuard.claimFirstShow())
        XCTAssertFalse(showGuard.claimFirstShow())
    }
}
