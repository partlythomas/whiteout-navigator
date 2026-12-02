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

/// The visible map area, saved when the app goes to the background (R1.1).
public struct MapRegion: Codable, Equatable, Sendable {
    public var centerLat: Double
    public var centerLon: Double
    public var spanLat: Double
    public var spanLon: Double
    public init(centerLat: Double, centerLon: Double, spanLat: Double, spanLon: Double) {
        self.centerLat = centerLat; self.centerLon = centerLon; self.spanLat = spanLat; self.spanLon = spanLon
    }

    /// Where the map opens on the very first launch, before any position or saved area exists.
    public static let firstLaunch = MapRegion(centerLat: 61.5, centerLon: 8.5, spanLat: 2, spanLon: 2)

    /// The visible rectangle, used for "Download this view".
    public var bounds: GeoBounds {
        GeoBounds(south: centerLat - spanLat / 2, west: centerLon - spanLon / 2,
                  north: centerLat + spanLat / 2, east: centerLon + spanLon / 2)
    }

    /// A copy forced into valid map ranges (a corrupt or hand-edited file cannot break the map).
    public func clamped() -> MapRegion {
        MapRegion(centerLat: min(85, max(-85, centerLat)),
                  centerLon: min(180, max(-180, centerLon)),
                  spanLat: min(90, max(0.001, spanLat)),
                  spanLon: min(180, max(0.001, spanLon)))
    }
}

/// Convenience file names inside a base directory (Application Support in the app).
public struct AppStorage {
    public let target: JSONStore<Coordinate?>
    public let settings: JSONStore<GuidanceSettings>
    public let flags: JSONStore<AppFlags>
    public let mapRegion: JSONStore<MapRegion?>

    public init(directory: URL) {
        target = JSONStore(url: directory.appendingPathComponent("target.json"))
        settings = JSONStore(url: directory.appendingPathComponent("settings.json"))
        flags = JSONStore(url: directory.appendingPathComponent("flags.json"))
        mapRegion = JSONStore(url: directory.appendingPathComponent("map-region.json"))
    }
}
