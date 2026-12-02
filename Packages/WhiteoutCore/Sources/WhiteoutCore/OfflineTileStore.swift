import Foundation

public struct OfflineArea: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var bounds: GeoBounds
    public var minZoom: Int
    public var maxZoom: Int
    public var tileCount: Int
    public var bytes: Int
    public var complete: Bool
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, bounds: GeoBounds,
                minZoom: Int = TileMath.minZoom, maxZoom: Int = TileMath.maxZoom,
                tileCount: Int, bytes: Int = 0, complete: Bool = false, createdAt: Date = Date()) {
        self.id = id; self.name = name; self.bounds = bounds
        self.minZoom = minZoom; self.maxZoom = maxZoom
        self.tileCount = tileCount; self.bytes = bytes
        self.complete = complete; self.createdAt = createdAt
    }
}

/// Tiles at `<root>/Tiles/<z>/<x>/<y>.png` and the area list at `<root>/areas.json`.
public final class OfflineTileStore {
    public let root: URL
    private let areasStore: JSONStore<[OfflineArea]>
    private let fm = FileManager.default

    public init(root: URL) {
        self.root = root
        self.areasStore = JSONStore(url: root.appendingPathComponent("areas.json"))
    }

    public func tileURL(_ k: TileKey) -> URL {
        root.appendingPathComponent("Tiles/\(k.z)/\(k.x)/\(k.y).png")
    }

    public func hasTile(_ k: TileKey) -> Bool { fm.fileExists(atPath: tileURL(k).path) }

    public func readTile(_ k: TileKey) -> Data? { try? Data(contentsOf: tileURL(k)) }

    /// True for PNG or JPEG bytes. A captive-portal page or error body served with HTTP 200
    /// must never be saved as a tile.
    public static func isImage(_ d: Data) -> Bool {
        let png: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        if d.count >= 8, Array(d.prefix(8)) == png { return true }
        return d.count >= 3 && d[d.startIndex] == 0xFF && d[d.startIndex + 1] == 0xD8 && d[d.startIndex + 2] == 0xFF
    }

    /// Keeps a cache bounded: deletes tiles older than `maxAge`, then the oldest until at most
    /// `maxTiles` remain. Returns how many were deleted.
    @discardableResult
    public func prune(maxTiles: Int, maxAge: TimeInterval, now: Date = Date()) -> Int {
        let base = root.appendingPathComponent("Tiles")
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
        guard let e = fm.enumerator(at: base, includingPropertiesForKeys: keys) else { return 0 }
        var files: [(URL, Date)] = []
        for case let u as URL in e {
            guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            files.append((u, v.contentModificationDate ?? .distantPast))
        }
        var removed = 0
        var keep: [(URL, Date)] = []
        for f in files {
            if now.timeIntervalSince(f.1) > maxAge { try? fm.removeItem(at: f.0); removed += 1 } else { keep.append(f) }
        }
        if keep.count > maxTiles {
            for f in keep.sorted(by: { $0.1 < $1.1 }).prefix(keep.count - maxTiles) {
                try? fm.removeItem(at: f.0); removed += 1
            }
        }
        return removed
    }

    public func writeTile(_ data: Data, for k: TileKey) throws {
        let u = tileURL(k)
        try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: u, options: .atomic)
    }

    public func areas() -> [OfflineArea] {
        lock.lock(); defer { lock.unlock() }
        return areasStore.load(default: [])
    }

    public func exists(_ id: UUID) -> Bool { areas().contains { $0.id == id } }

    /// Inserts or replaces an area record. With `onlyIfPresent`, a record that was deleted
    /// meanwhile is NOT brought back; returns false in that case.
    @discardableResult
    public func save(_ area: OfflineArea, onlyIfPresent: Bool = false) throws -> Bool {
        lock.lock(); defer { lock.unlock() }
        var all = areasStore.load(default: [])
        if let i = all.firstIndex(where: { $0.id == area.id }) { all[i] = area }
        else if onlyIfPresent { return false }
        else { all.append(area) }
        try areasStore.save(all)
        return true
    }

    /// True when some complete saved area covers the coordinate.
    public func isCovered(_ c: Coordinate) -> Bool {
        areas().contains { $0.complete && TileMath.contains($0.bounds, c) }
    }

    /// Size of a saved tile in bytes, 0 if missing.
    public func tileBytes(_ k: TileKey) -> Int {
        ((try? fm.attributesOfItem(atPath: tileURL(k).path))?[.size] as? NSNumber)?.intValue ?? 0
    }

    /// Removes the area and only the tiles that no other area needs (R2.4).
    public func delete(_ id: UUID) throws {
        lock.lock(); defer { lock.unlock() }
        let all = areasStore.load(default: [])
        guard let area = all.first(where: { $0.id == id }) else { return }
        let rest = all.filter { $0.id != id }
        var kept = Set<TileKey>()
        for a in rest { kept.formUnion(TileMath.tiles(in: a.bounds, minZoom: a.minZoom, maxZoom: a.maxZoom)) }
        for k in TileMath.tiles(in: area.bounds, minZoom: area.minZoom, maxZoom: area.maxZoom)
        where !kept.contains(k) {
            try? fm.removeItem(at: tileURL(k))
        }
        try areasStore.save(rest)
    }

    /// Serialises every read-modify-write of areas.json (downloader actor vs. main actor).
    private let lock = NSLock()
}
