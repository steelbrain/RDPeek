import Foundation
import RDPKit
import XCTest

final class RemoteAppSettingsTests: XCTestCase {
    func testItOpensAProgramOnlyWhenTurnedOn() {
        var settings = RemoteAppSettings()
        XCTAssertNil(settings.launch)
        settings.program = "||WordPad"
        settings.arguments = "/p a.rtf"
        settings.workingDirectory = "C:\\Work"
        XCTAssertNil(settings.launch, "Typed, but off")

        settings.isEnabled = true
        XCTAssertEqual(
            settings.launch,
            RDPRemoteApp(program: "||WordPad", arguments: "/p a.rtf", workingDirectory: "C:\\Work")
        )
        settings.program = ""
        XCTAssertNil(settings.launch)
    }

    func testAProgramIsNamedByItsAliasOrFile() {
        func name(_ program: String) -> String {
            RemoteAppSettings(isEnabled: true, program: program).name
        }
        XCTAssertEqual(name("||WordPad"), "WordPad")
        XCTAssertEqual(name(#"C:\Windows\System32\notepad.EXE"#), "notepad")
        XCTAssertEqual(name("/usr/bin/xterm"), "xterm")
        XCTAssertEqual(name("calc"), "calc")
    }

    func testValidationTrimsAndRefusesWhatCouldNotOpen() throws {
        let typed = RemoteAppSettings(isEnabled: true, program: " ||WordPad\n", arguments: " a ", workingDirectory: " C:\\ ")
        XCTAssertEqual(
            try typed.validated(),
            RemoteAppSettings(isEnabled: true, program: "||WordPad", arguments: " a ", workingDirectory: "C:\\")
        )

        for program in ["", "  ", "||"] {
            XCTAssertThrowsError(try RemoteAppSettings(isEnabled: true, program: program).validated()) { error in
                XCTAssertEqual(error as? RemoteAppSettingsError, .missingProgram)
            }
        }
        for settings in [
            RemoteAppSettings(isEnabled: true, program: String(repeating: "a", count: 261)),
            RemoteAppSettings(isEnabled: true, program: "a", arguments: String(repeating: "a", count: 8001)),
            RemoteAppSettings(isEnabled: true, program: "a", workingDirectory: String(repeating: "a", count: 261)),
        ] {
            XCTAssertThrowsError(try settings.validated()) { error in
                XCTAssertEqual(error as? RemoteAppSettingsError, .tooLong)
            }
        }
        // Off, nothing typed stands in the way of saving the PC.
        XCTAssertNoThrow(try RemoteAppSettings(isEnabled: false, program: "").validated())
    }

    func testWhatRDPKitTakesAtMostIsAccepted() throws {
        // RDPKit refuses a longer one before it connects.
        let settings = try RemoteAppSettings(
            isEnabled: true,
            program: String(repeating: "a", count: 260),
            arguments: String(repeating: "a", count: 8000),
            workingDirectory: String(repeating: "a", count: 260)
        ).validated()
        XCTAssertNotNil(settings.launch)
    }
}
