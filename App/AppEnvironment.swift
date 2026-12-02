import Foundation
import Combine
import WhiteoutCore

/// Wires storage, services and the guidance controller together (design section 3).
@MainActor
final class AppEnvironment: ObservableObject {
    let storage: WhiteoutCore.AppStorage
    let tileStore: OfflineTileStore
    let tileCache: OfflineTileStore
    let location = LocationService()
    let controller: GuidanceController

    @Published var target: Coordinate? { didSet { try? storage.target.save(target) } }
    @Published var settings: GuidanceSettings {
        didSet { try? storage.settings.save(settings); controller.updateSettings(settings) }
    }
    @Published var flags: AppFlags { didSet { try? storage.flags.save(flags) } }
    @Published var areasVersion = 0
    /// Why location cannot work right now (denied, or Precise Location off), shown as a sheet.
    @Published var permissionProblem: LocationAuthResult?
    /// The area being downloaded, so it cannot be deleted mid-download.
    @Published private(set) var downloadingAreaID: UUID?
    @Published var downloadProgress: DownloadProgress?
    @Published var downloadError: String?

    private var downloader: TileDownloader?
    private var bag = Set<AnyCancellable>()

    /// Tile network fetch for the map; nil = OpenTopoMap. UI tests use an offline stub.
    let tileFetch: OfflineTileOverlay.Fetch?

    init(directory: URL? = nil, tileFetch: OfflineTileOverlay.Fetch? = nil) {
        self.tileFetch = tileFetch
        let dir = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("WhiteoutNavigator", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        storage = WhiteoutCore.AppStorage(directory: dir)
        tileStore = OfflineTileStore(root: dir)
        // Tiles seen while browsing. Kept in Caches: iOS may clear it when space runs low,
        // which is why trips should still use a downloaded area.
        let cacheDir = directory.map { $0.appendingPathComponent("Cache", isDirectory: true) }
            ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("WhiteoutNavigatorTiles", isDirectory: true)
        tileCache = OfflineTileStore(root: cacheDir)
        controller = GuidanceController(location: location)
        target = storage.target.load(default: nil)
        settings = storage.settings.load(default: GuidanceSettings()).clamped()
        flags = storage.flags.load(default: AppFlags())
        initialMapRegion = (storage.mapRegion.load(default: nil) ?? .firstLaunch).clamped()
        mapRegion = initialMapRegion
        controller.updateSettings(settings)
        controller.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &bag)
        location.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &bag)
        location.startPassiveIfAllowed()
        reloadAreas()
        // Keep the browse cache bounded (design section 9).
        Task.detached(priority: .background) { [tileCache] in
            tileCache.prune(maxTiles: OfflineTileOverlay.cacheMaxTiles, maxAge: OfflineTileOverlay.cacheMaxAge)
        }
    }

    /// Downloaded areas, kept in memory so views never read the disk while rendering.
    @Published private(set) var areas: [OfflineArea] = []

    /// Where the map opens: the last area the user looked at, or a default on first launch (R1.1).
    /// The map still jumps to the user's position on the first fix.
    let initialMapRegion: MapRegion
    /// The current visible area. Updated at the end of each pan (not published, so panning
    /// does not re-render the screens) and written to disk only when the app goes to the background.
    var mapRegion: MapRegion

    func saveMapRegion() { try? storage.mapRegion.save(mapRegion) }

    private func reloadAreas() { areas = tileStore.areas() }

    /// Only complete areas count: a half-finished download must still show the "no offline map" warning.
    func isCovered(_ c: Coordinate) -> Bool { areas.contains { $0.complete && TileMath.contains($0.bounds, c) } }

    /// Language for screens and speech, from the setting (R11).
    var lang: Language { settings.language.resolved() }

    /// English or Norwegian text for the current language.
    func t(_ english: String, _ norwegian: String) -> String { lang.t(english, norwegian) }

    // MARK: guidance

    func startGuidance() {
        guard let t = target else { return }
        Task {
            let result = await controller.start(target: t, settings: settings)
            if result != .ok { permissionProblem = result }
        }
    }

    func startSimulation() {
        guard let t = target else { return }
        Task { _ = await controller.start(target: t, settings: settings,
                                          scenario: SimulationScenario.make(to: t)) }
    }

    // MARK: offline areas

    func download(bounds: GeoBounds) {
        let count = TileMath.count(in: bounds)
        guard TileMath.isAllowed(bounds) else {
            let detail = TileMath.detailCount(in: bounds), limit = TileMath.maxDetailTiles
            downloadError = t("Area too big (\(detail) detailed tiles, OpenTopoMap allows \(limit)). Zoom in and try again.",
                              "Området er for stort (\(detail) detaljerte fliser, OpenTopoMap tillater \(limit)). Zoom inn og prøv igjen.")
            return
        }
        let name = t("Area", "Område") + " " + Date().formatted(Date.FormatStyle(date: .abbreviated, time: .shortened)
            .locale(lang.locale))
        run(OfflineArea(name: name, bounds: bounds, tileCount: count))
    }

    /// Finishes an incomplete or interrupted area under the same record. Tiles already on disk
    /// are skipped, so only the missing ones are fetched.
    func retry(_ area: OfflineArea) { run(area) }

    private func run(_ area: OfflineArea) {
        guard downloader == nil else { return }
        downloadError = nil
        let d = TileDownloader(store: tileStore, fetch: tileFetch)
        downloader = d
        downloadingAreaID = area.id
        downloadProgress = DownloadProgress(done: 0, failed: 0, total: area.tileCount, bytes: 0)
        Task {
            do {
                let done = try await d.download(area) { p in
                    Task { @MainActor in self.downloadProgress = p }
                }
                if !done.complete {
                    downloadError = t("Some tiles could not be downloaded. Tap Retry to finish the area.",
                                      "Noen fliser kunne ikke lastes ned. Trykk Prøv igjen for å fullføre området.")
                }
            } catch DownloadError.cancelled {
            } catch {
                downloadError = t("Download failed: ", "Nedlasting feilet: ") + error.localizedDescription
            }
            downloadProgress = nil
            downloader = nil
            downloadingAreaID = nil
            reloadAreas(); areasVersion += 1
        }
    }

    func cancelDownload() { Task { await downloader?.cancel() } }

    func delete(_ area: OfflineArea) {
        // The area being downloaded cannot be deleted (the screen hides the action too);
        // cancel the download first, which removes it.
        guard area.id != downloadingAreaID else { cancelDownload(); return }
        try? tileStore.delete(area.id)
        reloadAreas(); areasVersion += 1
    }

    /// True when Norwegian is chosen but the phone has no Norwegian voice, so speech is English (R11.3).
    var norwegianVoiceMissing: Bool {
        lang == .norwegian && controller.language == .english
    }
}
