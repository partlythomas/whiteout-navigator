import Foundation

public struct TileKey: Hashable, Codable, Sendable {
    public var z: Int, x: Int, y: Int
    public init(z: Int, x: Int, y: Int) { self.z = z; self.x = x; self.y = y }
}

public struct GeoBounds: Codable, Equatable, Sendable {
    public var south: Double, west: Double, north: Double, east: Double
    public init(south: Double, west: Double, north: Double, east: Double) {
        self.south = south; self.west = west; self.north = north; self.east = east
    }
}

/// Web Mercator tile maths (design section 9).
public enum TileMath {
    public static let minZoom = 10
    public static let maxZoom = 15
    /// Zoom from which OpenTopoMap counts tiles as "detailed" for its offline limit.
    public static let detailZoom = 13
    public static let maxDetailTiles = 250
    /// Highest zoom shown online (OpenTopoMap serves up to 17).
    public static let maxOnlineZoom = 17
    public static let averageTileBytes = 20_000

    public static func tileX(lon: Double, z: Int) -> Int {
        let n = Double(1 << z)
        return min(Int(n) - 1, max(0, Int(floor((lon + 180) / 360 * n))))
    }

    public static func tileY(lat: Double, z: Int) -> Int {
        let n = Double(1 << z)
        let clamped = min(85.0511, max(-85.0511, lat)) * .pi / 180
        let v = (1 - asinh(tan(clamped)) / .pi) / 2 * n
        return min(Int(n) - 1, max(0, Int(floor(v))))
    }

    /// All tiles covering `bounds` for zooms minZoom...maxZoom.
    public static func tiles(in b: GeoBounds, minZoom: Int = minZoom, maxZoom: Int = maxZoom) -> [TileKey] {
        var out: [TileKey] = []
        for z in minZoom...maxZoom {
            let x0 = tileX(lon: b.west, z: z), x1 = tileX(lon: b.east, z: z)
            let y0 = tileY(lat: b.north, z: z), y1 = tileY(lat: b.south, z: z)
            for x in x0...max(x0, x1) { for y in y0...max(y0, y1) { out.append(TileKey(z: z, x: x, y: y)) } }
        }
        return out
    }

    public static func count(in b: GeoBounds, minZoom: Int = minZoom, maxZoom: Int = maxZoom) -> Int {
        var n = 0
        for z in minZoom...maxZoom {
            let x0 = tileX(lon: b.west, z: z), x1 = tileX(lon: b.east, z: z)
            let y0 = tileY(lat: b.north, z: z), y1 = tileY(lat: b.south, z: z)
            n += (max(x0, x1) - x0 + 1) * (max(y0, y1) - y0 + 1)
        }
        return n
    }

    public static func estimatedBytes(tileCount: Int) -> Int { tileCount * averageTileBytes }

    /// OpenTopoMap forbids saving more than 250 tiles at zoom 13 or higher for offline use (R2.1).
    public static func detailCount(in b: GeoBounds, maxZoom: Int = maxZoom) -> Int {
        maxZoom < detailZoom ? 0 : count(in: b, minZoom: detailZoom, maxZoom: maxZoom)
    }

    public static func isAllowed(_ b: GeoBounds, maxZoom: Int = maxZoom) -> Bool {
        detailCount(in: b, maxZoom: maxZoom) <= maxDetailTiles
    }

    /// Same rule for a ready list of tiles.
    public static func isAllowed(_ tiles: [TileKey]) -> Bool {
        tiles.filter { $0.z >= detailZoom }.count <= maxDetailTiles
    }

    public static func contains(_ b: GeoBounds, _ c: Coordinate) -> Bool {
        c.lat >= b.south && c.lat <= b.north && c.lon >= b.west && c.lon <= b.east
    }
}
