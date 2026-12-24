import Foundation
import RDPKit

/// A folder of this Mac a PC's sessions share with the remote computer,
/// which sees it as a drive: `\\tsclient\<name>` on Windows.
struct SharedFolder: Codable, Equatable, Hashable, Identifiable, Sendable {
    /// The folder's absolute path.
    var path: String

    init(path: String) {
        self.path = path
    }

    init(url: URL) {
        path = url.standardizedFileURL.path(percentEncoded: false)
        // One spelling per folder, so adding it twice is seen.
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
    }

    var id: String {
        path
    }

    var url: URL {
        URL(fileURLWithPath: path, isDirectory: true)
    }

    /// The path as macOS shows it, the home folder as `~`.
    var displayPath: String {
        (path as NSString).abbreviatingWithTildeInPath
    }

    /// The drives a session shares the folders as, each under a name of its
    /// own, in the folders' order.
    static func drives(for folders: [SharedFolder]) -> [RDPSharedDrive] {
        var taken: Set<String> = []
        return folders.map { folder in
            let base = folder.driveName
            var name = base
            var number = 2
            // Windows compares share names without case.
            while taken.insert(name.lowercased()).inserted == false {
                name = "\(base)_\(number)"
                number += 1
            }
            return RDPSharedDrive(name: name, url: folder.url)
        }
    }

    /// The folder's name in the characters a drive's may have: RDPKit sends
    /// ASCII without spaces, each other character as `_`, so letters of
    /// other scripts and accents become Latin ones first.
    private var driveName: String {
        let name = (path as NSString).lastPathComponent
        let latin = name.applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false) ?? name
        let characters = latin.unicodeScalars.map { scalar -> Character in
            guard scalar.isASCII, scalar.value > 0x20, scalar.value < 0x7F,
                  "<>\"/\\|:*?".unicodeScalars.contains(scalar) == false
            else {
                return "_"
            }
            return Character(scalar)
        }
        let driveName = String(characters)
        // The whole disk, or a name with nothing left to read.
        return driveName.allSatisfy { $0 == "_" } ? "Mac" : driveName
    }
}
