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

    public func writeTile(_ data: Data, for k: TileKey) throws {
        let u = tileURL(k)
        try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: u, options: .atomic)
    }

    public func areas() -> [OfflineArea] { areasStore.load(default: []) }

    public func save(_ area: OfflineArea) throws {
        var all = areas()
        if let i = all.firstIndex(where: { $0.id == area.id }) { all[i] = area } else { all.append(area) }
        try areasStore.save(all)
    }

    /// True when some saved area covers the coordinate.
    public func isCovered(_ c: Coordinate) -> Bool {
        areas().contains { TileMath.contains($0.bounds, c) }
    }

    /// Removes the area and only the tiles that no other area needs (R2.4).
    public func delete(_ id: UUID) throws {
        let all = areas()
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
}
