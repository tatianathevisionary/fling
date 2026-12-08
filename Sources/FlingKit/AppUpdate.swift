import Foundation

/// A dotted release version ("1.1.0", "1.0"). Missing parts count as 0, so
/// "1.1" == "1.1.0".
public struct AppVersion: Comparable, CustomStringConvertible, Sendable {
    public let parts: [Int]

    public init?(_ text: String) {
        let pieces = text.trimmingCharacters(in: .whitespaces).split(separator: ".")
        let numbers = pieces.compactMap { Int($0) }
        guard !numbers.isEmpty, numbers.count == pieces.count else { return nil }
        parts = numbers
    }

    public var description: String { parts.map(String.init).joined(separator: ".") }

    public static func < (a: AppVersion, b: AppVersion) -> Bool {
        let n = max(a.parts.count, b.parts.count)
        for i in 0..<n {
            let x = i < a.parts.count ? a.parts[i] : 0
            let y = i < b.parts.count ? b.parts[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    public static func == (a: AppVersion, b: AppVersion) -> Bool { !(a < b) && !(b < a) }
}

/// Where the latest released version is read from.
public protocol UpdateFeed: Sendable {
    func latestVersion() async throws -> String?
}

/// The installers serve whatever is on `main`, so `main`'s Info.plist is the
/// released version. The request is a plain GET of a public file, the same
/// one the installers download: no identifiers, cookies or cache.
public struct GitHubUpdateFeed: UpdateFeed {
    public static let infoPlistURL =
        URL(string: "https://raw.githubusercontent.com/tatianathevisionary/fling/main/Resources/Info.plist")!

    public init() {}

    public func latestVersion() async throws -> String? {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(from: Self.infoPlistURL)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return AppUpdate.version(fromInfoPlist: data)
    }
}

public enum AppUpdate {
    /// How often the background check may contact GitHub.
    public static let checkInterval: TimeInterval = 24 * 60 * 60

    public static let installerURL =
        "https://raw.githubusercontent.com/tatianathevisionary/fling/main/Scripts/get-fling.sh"

    /// The installer replaces the app, quits this copy and opens the new one,
    /// so it outlives the call; the timeout only stops a stuck download.
    public static let installTimeout: TimeInterval = 600

    static func version(fromInfoPlist data: Data) -> String? {
        let plist = try? PropertyListSerialization.propertyList(from: data, format: nil)
        return (plist as? [String: Any])?["CFBundleShortVersionString"] as? String
    }

    /// The remote version when it is newer than the installed one.
    public static func newerVersion(remote: String?, installed: String?) -> String? {
        guard let remote, let r = AppVersion(remote) else { return nil }
        guard let installed, let i = AppVersion(installed) else { return nil }
        return i < r ? r.description : nil
    }

    public static func isDue(lastCheck: Date?, now: Date = Date()) -> Bool {
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= checkInterval || now < lastCheck
    }

    /// Runs the same installer as the README one-liner.
    public static func runInstaller(runner: ProcessRunning) throws -> ProcessResult {
        let script = #"set -e; t="$(mktemp -d)"; curl -fsSL "$1" -o "$t/get-fling.sh"; bash "$t/get-fling.sh""#
        return try runner.run("/bin/bash", ["-c", script, "fling-update", installerURL],
                              timeout: installTimeout)
    }
}
