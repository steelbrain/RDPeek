import Foundation
import RDPKit
import XCTest

final class SharedFolderTests: XCTestCase {
    private func driveNames(_ paths: String...) -> [String] {
        SharedFolder.drives(for: paths.map(SharedFolder.init(path:))).map(\.name)
    }

    func testADriveIsNamedAfterItsFolder() {
        XCTAssertEqual(driveNames("/Users/me/Shared"), ["Shared"])
    }

    func testADriveNameHasOnlyCharactersTheServerGets() {
        // RDPKit would send these as "_" itself; the editor shows the name
        // the server really has.
        XCTAssertEqual(driveNames("/Users/me/My Files"), ["My_Files"])
        XCTAssertEqual(driveNames("/Users/me/a:b"), ["a_b"])
        XCTAssertEqual(driveNames("/Users/me/Café"), ["Cafe"])
        XCTAssertEqual(driveNames("/Users/me/Документы"), ["Dokumenty"])
    }

    func testAFolderWithNoNameToReadIsCalledMac() {
        XCTAssertEqual(driveNames("/"), ["Mac"])
        XCTAssertEqual(driveNames("/Users/me/🗂️"), ["Mac"])
    }

    func testFoldersOfOneNameGetNamesOfTheirOwn() {
        XCTAssertEqual(driveNames("/a/Work", "/b/work", "/c/Work"), ["Work", "work_2", "Work_3"])
        // Also when a folder has the name another would get.
        XCTAssertEqual(driveNames("/a/Work_2", "/a/Work", "/b/Work"), ["Work_2", "Work", "Work_3"])
    }

    func testAPathInTheHomeFolderShowsItAsATilde() {
        func shown(_ path: String) -> String {
            SharedFolder(path: path).displayPath(home: "/Users/me")
        }
        XCTAssertEqual(shown("/Users/me/Shared"), "~/Shared")
        XCTAssertEqual(shown("/Users/me"), "~")
        XCTAssertEqual(shown("/Users/meg/Shared"), "/Users/meg/Shared")
        XCTAssertEqual(shown("/Volumes/Disk"), "/Volumes/Disk")
    }

    func testAChosenFolderKeepsABookmarkThatIsSavedWithIt() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: url)
        }
        let folder = try SharedFolder(chosen: url)
        XCTAssertNotNil(folder.bookmark)
        XCTAssertEqual(folder.id, SharedFolder(url: url).id)
        XCTAssertEqual(try JSONDecoder().decode(SharedFolder.self, from: JSONEncoder().encode(folder)), folder)
    }

    func testChoosingAFolderThatIsGoneFails() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        XCTAssertThrowsError(try SharedFolder(chosen: url))
    }

    func testAFolderHasOneSpelling() {
        let folder = SharedFolder(url: URL(fileURLWithPath: "/Users/me/Shared/", isDirectory: true))
        XCTAssertEqual(folder.path, "/Users/me/Shared")
        XCTAssertEqual(SharedFolder(url: URL(fileURLWithPath: "/Users/me/x/../Shared")), folder)
        XCTAssertEqual(SharedFolder(url: URL(fileURLWithPath: "/", isDirectory: true)).path, "/")
    }
}
