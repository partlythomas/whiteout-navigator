import MapKit
import Network
import UIKit
import WhiteoutCore

/// OpenTopoMap everywhere, Apple's map never (R1.4, R2.3, R2.6).
/// Order: downloaded areas → tiles seen before (cache) → network, saved to the cache.
/// With no tile at this zoom, the closest coarser saved tile is enlarged (blurry, never blank
/// while one exists). Past OpenTopoMap's last zoom the last server zoom is enlarged.
/// With nothing at all, the tile fails (blank, retried later when online).
final class OfflineTileOverlay: MKTileOverlay {
    typealias Fetch = @Sendable (URL) async throws -> Data

    private let areas: OfflineTileStore
    private let cache: OfflineTileStore
    private let fetch: Fetch

    /// How many zoom levels up to look for a coarser tile to enlarge. 8 levels leaves a 1 px
    /// crop of a 256 px tile, the most that can still be cut out.
    static let overzoomLevels = 8

    /// Deepest zoom the overlay serves: every zoom the server's last tiles can be enlarged to.
    /// MapKit asks for tiles about one zoom deeper than the map shows on a 3x screen, and past
    /// the overlay's last zoom it drew Apple's map again (#16), so this sits well past
    /// `maxUserZoom`.
    static let maxDisplayZoom = TileMath.maxOnlineZoom + overzoomLevels

    /// Deepest zoom the user can pinch to, in map zoom levels (256-point tiles). The map springs
    /// back from deeper zooms; there the topo map is only enlarged pixels anyway.
    static let maxUserZoom = 21.0

    /// Called when a tile could not be loaded while online, so the map can ask again later:
    /// MapKit never retries a failed tile by itself, which left blank holes (#18).
    var onLoadFailed: (() -> Void)?

    /// One network fetch per tile at a time. Deep zooms enlarge one server tile into many map
    /// tiles; without this each of them fetched the same tile, the server refused some
    /// and those map tiles stayed blank (#18).
    private let inFlightLock = NSLock()
    private var inFlight: [TileKey: Task<Data, Error>] = [:]

    /// Shared network session: few connections, a clear User-Agent (OpenTopoMap asks for light use).
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.httpMaximumConnectionsPerHost = 2
        c.timeoutIntervalForRequest = 6       // weak mountain signal: fall back quickly
        c.httpAdditionalHeaders = ["User-Agent": "WhiteoutNavigator/1.0 (iOS ski navigation app)"]
        return URLSession(configuration: c)
    }()

    static let liveFetch: Fetch = { url in
        let (data, resp) = try await session.data(from: url)
        guard (resp as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    init(areas: OfflineTileStore, cache: OfflineTileStore, fetch: Fetch? = nil) {
        self.areas = areas
        self.cache = cache
        self.fetch = fetch ?? Self.liveFetch
        super.init(urlTemplate: nil)
        canReplaceMapContent = true           // topo only: Apple's map never shows underneath
        minimumZ = 3
        maximumZ = Self.maxDisplayZoom      // deeper than the server: enlarged, never empty
        tileSize = CGSize(width: 256, height: 256)
    }

    /// A tile from disk: exact match first, else a coarser one enlarged. Nil when nothing is saved.
    func localTile(z: Int, x: Int, y: Int) -> Data? {
        let k = TileKey(z: z, x: x, y: y)
        if let d = areas.readTile(k) ?? cache.readTile(k) { return d }
        for up in 1...Self.overzoomLevels where z - up >= 0 {
            let p = TileKey(z: z - up, x: x >> up, y: y >> up)
            if let d = areas.readTile(p) ?? cache.readTile(p), let crop = Self.enlarge(d, levels: up, x: x, y: y) {
                return crop
            }
        }
        return nil
    }

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        let k = TileKey(z: path.z, x: path.x, y: path.y)
        if let d = areas.readTile(k) ?? cache.readTile(k) { result(d, nil); return }
        if path.z > TileMath.maxOnlineZoom { loadBeyondServerZoom(path, result: result); return }
        // No network at all: answer from disk at once instead of waiting for a timeout.
        if !Self.reachability.isOnline {
            if let d = localTile(z: path.z, x: path.x, y: path.y) { result(d, nil) }
            else { result(nil, URLError(.notConnectedToInternet)) }
            return
        }
        Task {
            do {
                result(try await self.fetchTile(k), nil)
            } catch {
                // Weak signal or refused: use a coarser saved tile, else leave it blank for now.
                if let d = self.localTile(z: path.z, x: path.x, y: path.y) { result(d, nil) }
                else { result(nil, error); self.onLoadFailed?() }
            }
        }
    }

    /// Zooms the server does not have: enlarge a saved tile, else fetch the tile at the server's
    /// last zoom that covers this one, keep it in the cache and enlarge it.
    private func loadBeyondServerZoom(_ path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        if let d = localTile(z: path.z, x: path.x, y: path.y) { result(d, nil); return }
        let up = path.z - TileMath.maxOnlineZoom
        let parent = TileKey(z: TileMath.maxOnlineZoom, x: path.x >> up, y: path.y >> up)
        guard Self.reachability.isOnline, up <= Self.overzoomLevels else {
            result(nil, URLError(.notConnectedToInternet)); return
        }
        Task {
            do {
                let d = try await self.fetchTile(parent)
                guard let crop = Self.enlarge(d, levels: up, x: path.x, y: path.y) else {
                    throw URLError(.cannotDecodeContentData)
                }
                result(crop, nil)
            } catch {
                if let d = self.localTile(z: path.z, x: path.x, y: path.y) { result(d, nil) }
                else { result(nil, error); self.onLoadFailed?() }
            }
        }
    }

    /// Fetches one server tile and keeps it in the cache. Callers asking for a tile that is
    /// already on its way share that fetch.
    func fetchTile(_ k: TileKey) async throws -> Data {
        let task: Task<Data, Error> = inFlightLock.withLock {
            if let t = inFlight[k] { return t }
            let t = Task { [cache, fetch] () throws -> Data in
                let d = try await fetch(Self.tileURL(k))
                // Only real images are kept; a captive-portal page served with 200 is not a tile.
                guard OfflineTileStore.isImage(d) else { throw URLError(.cannotDecodeContentData) }
                try? cache.writeTile(d, for: k)
                return d
            }
            inFlight[k] = t
            return t
        }
        defer { inFlightLock.withLock { if inFlight[k] == task { inFlight[k] = nil } } }
        return try await task.value
    }

    static func tileURL(_ k: TileKey) -> URL {
        URL(string: "https://\(["a", "b", "c"][(k.x + k.y) % 3]).tile.opentopomap.org/\(k.z)/\(k.x)/\(k.y).png")!
    }

    /// Browse-cache limits: a normal viewer cache, bounded and expiring (design section 9).
    static let cacheMaxTiles = 2000
    static let cacheMaxAge: TimeInterval = 7 * 86_400

    /// Network state, so offline loads never wait for a timeout.
    static let reachability = Reachability()

    final class Reachability: @unchecked Sendable {
        private let monitor = NWPathMonitor()
        private let lock = NSLock()
        private var online = true
        init() {
            monitor.pathUpdateHandler = { [weak self] p in
                guard let self else { return }
                self.lock.lock(); self.online = p.status == .satisfied; self.lock.unlock()
            }
            monitor.start(queue: DispatchQueue(label: "whiteout.reachability"))
        }
        var isOnline: Bool { lock.lock(); defer { lock.unlock() }; return online }
    }

    /// Cuts the part of a coarser tile that covers (x, y) at `levels` finer zoom and scales it to 256 px.
    static func enlarge(_ data: Data, levels: Int, x: Int, y: Int) -> Data? {
        guard let img = UIImage(data: data)?.cgImage else { return nil }
        let n = 1 << levels
        let w = img.width / n, h = img.height / n
        guard w > 0, h > 0,
              let part = img.cropping(to: CGRect(x: (x % n) * w, y: (y % n) * h, width: w, height: h))
        else { return nil }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: f).pngData { ctx in
            ctx.cgContext.interpolationQuality = .medium
            UIImage(cgImage: part).draw(in: CGRect(x: 0, y: 0, width: 256, height: 256))
        }
    }
}
