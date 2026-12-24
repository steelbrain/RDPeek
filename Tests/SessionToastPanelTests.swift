import AppKit
import XCTest

@MainActor
final class SessionToastPanelTests: XCTestCase {
    func testThePanelShowsAToastWithoutTakingEventsAndGoesWithIt() async throws {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            throw XCTSkip("Needs a display")
        }
        let model = SessionHUDModel()
        let panel = SessionToastPanel(model: model)
        defer {
            panel.close()
        }
        model.showToast("The remote computer refused a shared folder", systemImage: "folder.badge.questionmark")
        panel.show(on: screen)

        XCTAssertTrue(panel.isVisible)
        XCTAssertTrue(panel.ignoresMouseEvents)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertTrue(screen.frame.contains(panel.frame))

        // Longer than the panel waits: it stays while the toast does.
        try await Task.sleep(nanoseconds: 700_000_000)
        XCTAssertTrue(panel.isVisible)
        // Centered, however wide the toast is.
        XCTAssertEqual(panel.frame.midX, screen.visibleFrame.midX, accuracy: 1)
        XCTAssertGreaterThan(panel.frame.width, 600)
        model.toast = nil
        try await Task.sleep(nanoseconds: 900_000_000)
        XCTAssertFalse(panel.isVisible)
    }
}
