import Foundation
import RDPKit

/// A folder of this Mac a PC's sessions share with the remote computer,
/// which sees it as a drive: `\\tsclient\<name>` on Windows.
struct SharedFolder: Codable, Equatable, Hashable, Identifiable, Sendable {
    /// The folder's absolute path.
    var path: String
    /// Keeps the access to the folder that choosing it gave the app, which
    /// the App Sandbox otherwise ends when the app quits. Without one, a
    /// sandboxed app can't open the folder.
    var bookmark: Data?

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

    /// The folder the user chose in the open panel, with the access to it.
    init(chosen url: URL) throws {
        self.init(url: url)
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if isAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        bookmark = try url.bookmarkData(options: .withSecurityScope)
    }

    var id: String {
        path
    }

    var url: URL {
        URL(fileURLWithPath: path, isDirectory: true)
    }

    /// The path as macOS shows it, the home folder as `~`.
    var displayPath: String {
        displayPath(home: Self.userHome)
    }

    func displayPath(home: String) -> String {
        if path == home {
            return "~"
        }
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// The user's home folder. In the App Sandbox, Foundation's is the
    /// app's container.
    private static let userHome: String = {
        guard let home = getpwuid(getuid())?.pointee.pw_dir else {
            return NSHomeDirectory()
        }
        return String(cString: home)
    }()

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

/// The access to folders a session shares, from its start until it is
/// released. A folder whose bookmark leads elsewhere, as after it was moved,
/// is not opened: what is shared is what the PC's settings show.
final class SharedFolderAccess: Sendable {
    /// The folders that could be opened, as drives for the server, under
    /// the names the settings show. The App Sandbox tells that a folder is
    /// there without access to it too, so RDPKit would offer the server a
    /// drive that opens nothing.
    let drives: [RDPSharedDrive]
    /// Whether a folder could not be opened.
    let lacksFolder: Bool
    private let urls: [URL]

    init(to folders: [SharedFolder]) {
        let opened = zip(folders, SharedFolder.drives(for: folders)).compactMap { folder, drive in
            Self.startAccessing(folder).map { (url: $0, drive: drive) }
        }
        urls = opened.map(\.url)
        drives = opened.map(\.drive)
        lacksFolder = opened.count < folders.count
    }

    deinit {
        for url in urls {
            url.stopAccessingSecurityScopedResource()
        }
    }

    private static func startAccessing(_ folder: SharedFolder) -> URL? {
        var isStale = false
        guard let bookmark = folder.bookmark,
              // Neither mounts a disk nor asks for its password: a disk
              // that is not connected is reported as a missing folder.
              let url = try? URL(
                  resolvingBookmarkData: bookmark,
                  options: [.withSecurityScope, .withoutUI, .withoutMounting],
                  bookmarkDataIsStale: &isStale
              ),
              url.startAccessingSecurityScopedResource()
        else {
            return nil
        }
        guard isSameFolder(url, folder.url) else {
            url.stopAccessingSecurityScopedResource()
            return nil
        }
        return url
    }

    /// Whether both lead to one folder, whatever their spelling: a rename
    /// that only changes case leaves the saved path good on most disks.
    static func isSameFolder(_ first: URL, _ second: URL) -> Bool {
        func identifier(_ url: URL) -> (any NSObjectProtocol)? {
            let values = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.fileResourceIdentifierKey])
            return values?.fileResourceIdentifier
        }
        guard let first = identifier(first), let second = identifier(second) else {
            return false
        }
        return first.isEqual(second)
    }
}
