import Foundation

struct Project: Identifiable, Hashable, Sendable {
    let path: String
    var lastOpened: Date?
    var isFavorite: Bool

    var id: String { path }
    var url: URL { URL(fileURLWithPath: path, isDirectory: true) }
    var name: String {
        let name = url.lastPathComponent
        return name.isEmpty ? path : name
    }

    /// "~/Code/acme-api" style path; keeps the user's real Unicode characters.
    var abbreviatedPath: String { (path as NSString).abbreviatingWithTildeInPath }

    var exists: Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    /// Git detection: only looks for a `.git` entry in the folder itself.
    var isGitRepository: Bool {
        FileManager.default.fileExists(atPath: url.appendingPathComponent(".git").path)
    }

    var isHomeDirectory: Bool {
        url.standardizedFileURL.path == FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
    }

    static func normalizedPath(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }
}

enum RelativeTime {
    private static let formatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    static func string(_ date: Date?) -> String {
        guard let date else { return "" }
        if Date().timeIntervalSince(date) < 60 { return "just now" }
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
