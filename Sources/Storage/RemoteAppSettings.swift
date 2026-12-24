import Foundation
import RDPKit

/// The program a PC opens in place of its desktop, as a RemoteApp: the
/// program's windows show among the Mac's own. Off for a new PC; what was
/// typed stays while it is off.
struct RemoteAppSettings: Codable, Equatable, Sendable {
    var isEnabled = false
    /// The program's path on the PC, or `||` and the alias it is published
    /// under.
    var program = ""
    var arguments = ""
    var workingDirectory = ""

    /// What a session opens; nil for one that shows the desktop.
    var launch: RDPRemoteApp? {
        guard isEnabled, program.isEmpty == false else {
            return nil
        }
        return RDPRemoteApp(program: program, arguments: arguments, workingDirectory: workingDirectory)
    }

    /// The program as the user knows it: its alias, or its file's name
    /// without `.exe`.
    var name: String {
        if program.hasPrefix("||") {
            return String(program.dropFirst(2))
        }
        let file = program.split { $0 == "\\" || $0 == "/" }.last.map(String.init) ?? program
        return file.lowercased().hasSuffix(".exe") ? String(file.dropLast(4)) : file
    }

    /// The settings as saved, without the spaces around the program and the
    /// directory. Throws for a program that could not be opened: none, or
    /// one longer than RemoteApp takes.
    func validated() throws -> RemoteAppSettings {
        var settings = self
        settings.program = program.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.workingDirectory = workingDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isEnabled else {
            return settings
        }
        if settings.program.isEmpty || settings.name.isEmpty {
            throw RemoteAppSettingsError.missingProgram
        }
        // UTF-16 code units ([MS-RDPERP] 2.2.2.3.1).
        if settings.program.utf16.count > 260
            || settings.arguments.utf16.count > 8000
            || settings.workingDirectory.utf16.count > 260
        {
            throw RemoteAppSettingsError.tooLong
        }
        return settings
    }
}

extension RemoteAppSettings {
    /// Each field a version did not save falls back to a new PC's.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        program = try container.decodeIfPresent(String.self, forKey: .program) ?? ""
        arguments = try container.decodeIfPresent(String.self, forKey: .arguments) ?? ""
        workingDirectory = try container.decodeIfPresent(String.self, forKey: .workingDirectory) ?? ""
    }
}

enum RemoteAppSettingsError: Error, CustomStringConvertible {
    case missingProgram
    case tooLong

    var description: String {
        switch self {
        case .missingProgram:
            String(localized: "Enter the program to open, or turn off “Open a program instead of the desktop”.")
        case .tooLong:
            String(localized: "The program, its arguments or its working directory is too long. A path can have 260 characters, and the arguments 8000.")
        }
    }
}
