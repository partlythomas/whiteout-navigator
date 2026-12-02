import Foundation

public struct DownloadProgress: Equatable, Sendable {
    public var done: Int
    public var failed: Int
    public var total: Int
    public var bytes: Int
    public init(done: Int, failed: Int, total: Int, bytes: Int) {
        self.done = done; self.failed = failed; self.total = total; self.bytes = bytes
    }
}

public enum DownloadError: Error, Equatable { case tooManyTiles(Int), cancelled }

/// Throttled, resumable downloader. `fetch` is injectable so tests need no network.
public actor TileDownloader {
    public typealias Fetch = @Sendable (URL) async throws -> Data

    private let store: OfflineTileStore
    private let fetch: Fetch
    private let delayNanos: UInt64
    private let retries: Int
    private let urlTemplate: String
    private var cancelled = false

    public static let defaultTemplate = "https://tile.opentopomap.org/{z}/{x}/{y}.png"

    public init(store: OfflineTileStore,
                urlTemplate: String = TileDownloader.defaultTemplate,
                delayMillis: Int = 100, retries: Int = 3,
                fetch: Fetch? = nil) {
        self.store = store
        self.urlTemplate = urlTemplate
        self.delayNanos = UInt64(max(0, delayMillis)) * 1_000_000
        self.retries = retries
        self.fetch = fetch ?? Self.liveFetch
    }

    public func cancel() { cancelled = true }

    static let liveFetch: Fetch = { url in
        var req = URLRequest(url: url)
        req.setValue("WhiteoutNavigator/1.0 (offline ski navigation app)", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    func url(for k: TileKey) -> URL? {
        URL(string: urlTemplate.replacingOccurrences(of: "{z}", with: "\(k.z)")
            .replacingOccurrences(of: "{x}", with: "\(k.x)")
            .replacingOccurrences(of: "{y}", with: "\(k.y)"))
    }

    /// Downloads every missing tile of `area`. Existing tiles are skipped (resume).
    /// Cancelling removes the unfinished area; finishing saves it as complete or incomplete.
    @discardableResult
    public func download(_ area: OfflineArea,
                         progress: @Sendable (DownloadProgress) -> Void = { _ in }) async throws -> OfflineArea {
        let tiles = TileMath.tiles(in: area.bounds, minZoom: area.minZoom, maxZoom: area.maxZoom)
        guard TileMath.isAllowed(tiles) else {
            throw DownloadError.tooManyTiles(tiles.filter { $0.z >= TileMath.detailZoom }.count)
        }
        cancelled = false
        var a = area
        a.tileCount = tiles.count
        var p = DownloadProgress(done: 0, failed: 0, total: tiles.count, bytes: 0)
        try store.save(a)

        for (i, k) in tiles.enumerated() {
            if cancelled {
                try store.delete(a.id)
                throw DownloadError.cancelled
            }
            // The area was deleted while downloading: stop, and never bring it back.
            if i % 10 == 0, !store.exists(a.id) { throw DownloadError.cancelled }
            if store.hasTile(k) {
                p.done += 1
                p.bytes += store.tileBytes(k)      // keep the area's real size after a retry
            } else if let u = url(for: k), let data = await fetchWithRetry(u) {
                try store.writeTile(data, for: k)
                p.done += 1; p.bytes += data.count
            } else {
                p.failed += 1
            }
            progress(p)
            if delayNanos > 0 { try? await Task.sleep(nanoseconds: delayNanos) }
        }
        a.bytes = p.bytes
        a.complete = p.failed == 0
        guard try store.save(a, onlyIfPresent: true) else { throw DownloadError.cancelled }
        return a
    }

    private func fetchWithRetry(_ u: URL) async -> Data? {
        for attempt in 0..<max(1, retries) {
            // Only real image bytes count; anything else is a failed tile, never saved.
            if let d = try? await fetch(u), OfflineTileStore.isImage(d) { return d }
            if attempt < retries - 1 && delayNanos > 0 {
                try? await Task.sleep(nanoseconds: delayNanos * UInt64(1 << attempt))
            }
        }
        return nil
    }
}
