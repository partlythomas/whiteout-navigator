import Foundation
import WhiteoutCore

/// Launch arguments used by the UI tests (`UITests/`). A normal launch has none of them.
enum LaunchOptions {
    /// Fresh data folder, safety notice already accepted, no tile network.
    static let uiTesting = "-uiTesting"
    /// Adds one complete and one incomplete offline area to the fresh data folder.
    static let seedAreas = "-seedAreas"
    /// Sets a target at this point before launch.
    static let seedTarget = "-seedTarget"
    /// Like -uiTesting with a target and an area, but with live OpenTopoMap tiles: for README screenshots.
    static let screenshots = "-screenshots"
    /// App Store screenshots: like -screenshots, and the yellow "Simulation" label is hidden.
    static let storeScreenshots = "-storeScreenshots"

    static var hidesSimulationLabel: Bool { ProcessInfo.processInfo.arguments.contains(storeScreenshots) }

    static let seedTargetCoordinate = Coordinate(lat: 61.52, lon: 8.52)
}

extension AppEnvironment {
    /// The environment for this launch: the real one, or an isolated one for UI tests.
    static func forLaunch(arguments: [String] = ProcessInfo.processInfo.arguments) -> AppEnvironment {
        let shots = arguments.contains(LaunchOptions.screenshots)
        guard arguments.contains(LaunchOptions.uiTesting) || shots else { return AppEnvironment() }

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("whiteout-uitest-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let storage = WhiteoutCore.AppStorage(directory: dir)
        var flags = AppFlags(); flags.safetyNoticeAccepted = true
        try? storage.flags.save(flags)
        // Open on a fixed area so the test's long-presses land in a known place.
        try? storage.mapRegion.save(shots
            ? MapRegion(centerLat: 61.512, centerLon: 8.52, spanLat: 0.05, spanLon: 0.05)
            : MapRegion(centerLat: 61.5, centerLon: 8.5, spanLat: 0.2, spanLon: 0.2))
        if arguments.contains(LaunchOptions.seedTarget) || shots {
            try? storage.target.save(LaunchOptions.seedTargetCoordinate)
        }
        if arguments.contains(LaunchOptions.seedAreas) || shots {
            let store = OfflineTileStore(root: dir)
            let b = GeoBounds(south: 61.45, west: 8.45, north: 61.55, east: 8.55)
            try? store.save(OfflineArea(name: "Complete area", bounds: b, minZoom: 10, maxZoom: 10,
                                        tileCount: 1, bytes: 1_200_000, complete: true))
            try? store.save(OfflineArea(name: "Unfinished area", bounds: b, minZoom: 10, maxZoom: 10,
                                        tileCount: 1, bytes: 300_000, complete: false))
        }
        // No network in UI tests: tiles fail and the map stays blank. Screenshot mode keeps live tiles.
        if shots { return AppEnvironment(directory: dir) }
        return AppEnvironment(directory: dir, tileFetch: { _ in throw URLError(.notConnectedToInternet) })
    }
}
