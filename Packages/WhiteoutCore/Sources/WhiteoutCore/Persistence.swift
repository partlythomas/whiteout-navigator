import Foundation
import os

/// Atomic JSON file store (design section 11).
public struct JSONStore<T: Codable> {
    public let url: URL
    private static var log: Logger { Logger(subsystem: "WhiteoutNavigator", category: "persistence") }

    public init(url: URL) { self.url = url }

    /// Returns the saved value, or `fallback` if missing or unreadable.
    public func load(default fallback: T) -> T {
        guard let data = try? Data(contentsOf: url) else { return fallback }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch {
            Self.log.error("corrupt file \(url.lastPathComponent, privacy: .public): \(String(describing: error), privacy: .public)")
            return fallback
        }
    }

    public func save(_ value: T) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}

public struct AppFlags: Codable, Equatable {
    public var safetyNoticeAccepted = false
    public init() {}
}

/// Convenience file names inside a base directory (Application Support in the app).
public struct AppStorage {
    public let target: JSONStore<Coordinate?>
    public let settings: JSONStore<GuidanceSettings>
    public let flags: JSONStore<AppFlags>

    public init(directory: URL) {
        target = JSONStore(url: directory.appendingPathComponent("target.json"))
        settings = JSONStore(url: directory.appendingPathComponent("settings.json"))
        flags = JSONStore(url: directory.appendingPathComponent("flags.json"))
    }
}
