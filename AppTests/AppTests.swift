// Covers: R1.4, R2.3, R2.6 (OpenTopoMap overlay: disk first, then network with caching,
// coarser tiles enlarged offline), R1.6 / R8.5 (environment persistence)
import XCTest
import MapKit
import UIKit
import WhiteoutCore
@testable import WhiteoutNavigator

final class OfflineOverlayTests: XCTestCase {
    private var dirs: [URL] = []
    override func tearDown() { dirs.forEach { try? FileManager.default.removeItem(at: $0) } }

    private func store() -> OfflineTileStore {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("wn-\(UUID().uuidString)")
        dirs.append(d)
        return OfflineTileStore(root: d)
    }

    /// A real 256 px PNG so the enlarge path can decode it.
    private func png(_ color: UIColor = .green) -> Data {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: f).pngData { ctx in
            color.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
        }
    }

    private func load(_ o: OfflineTileOverlay, z: Int, x: Int, y: Int) -> (Data?, Error?) {
        let done = expectation(description: "tile")
        var out: (Data?, Error?) = (nil, nil)
        o.loadTile(at: MKTileOverlayPath(x: x, y: y, z: z, contentScaleFactor: 1)) { d, e in out = (d, e); done.fulfill() }
        wait(for: [done], timeout: 2)
        return out
    }

    func testSettings() {
        let o = OfflineTileOverlay(areas: store(), cache: store(), fetch: { _ in throw URLError(.notConnectedToInternet) })
        XCTAssertTrue(o.canReplaceMapContent, "Apple's map must never show under the topo map")
        XCTAssertEqual(o.maximumZ, 25, "zooms past OpenTopoMap's last one are drawn enlarged, not left to Apple's map")
    }

    func testDownloadedAreaWinsWithoutNetwork() throws {
        let areas = store()
        try areas.writeTile(Data([9, 9, 9]), for: TileKey(z: 12, x: 3, y: 4))
        let o = OfflineTileOverlay(areas: areas, cache: store(), fetch: { _ in XCTFail("no network expected"); return Data() })
        XCTAssertEqual(load(o, z: 12, x: 3, y: 4).0, Data([9, 9, 9]))
    }

    func testNetworkTileIsCachedForOfflineUse() throws {
        let cache = store()
        let tile = png()
        let o = OfflineTileOverlay(areas: store(), cache: cache, fetch: { url in
            XCTAssertTrue(url.absoluteString.contains("tile.opentopomap.org/14/100/200.png"))
            return tile
        })
        XCTAssertEqual(load(o, z: 14, x: 100, y: 200).0, tile)
        XCTAssertEqual(cache.readTile(TileKey(z: 14, x: 100, y: 200)), tile)
    }

    func testNonImageBodyIsNeverCached() throws {
        let cache = store()
        let o = OfflineTileOverlay(areas: store(), cache: cache, fetch: { _ in Data("<html>Wi-Fi login</html>".utf8) })
        let (d, e) = load(o, z: 14, x: 5, y: 6)
        XCTAssertNil(d)
        XCTAssertNotNil(e)
        XCTAssertNil(cache.readTile(TileKey(z: 14, x: 5, y: 6)))
    }

    func testOfflineEnlargesCoarserTile() throws {
        let areas = store()
        try areas.writeTile(png(), for: TileKey(z: 15, x: 10, y: 20))
        let o = OfflineTileOverlay(areas: areas, cache: store(), fetch: { _ in throw URLError(.notConnectedToInternet) })
        let (d, e) = load(o, z: 17, x: 41, y: 82)        // inside z15 (10, 20)
        XCTAssertNil(e)
        let img = try XCTUnwrap(d.flatMap(UIImage.init(data:)))
        XCTAssertEqual(img.size.width * img.scale, 256)
    }

    // #18: past the server's last zoom (17) the z17 tile is fetched once, cached and enlarged.
    func testZoomBeyondTheServerEnlargesItsLastZoom() throws {
        let cache = store()
        let tile = png()
        final class Asked: @unchecked Sendable { var urls: [String] = [] }
        let asked = Asked()
        let o = OfflineTileOverlay(areas: store(), cache: cache, fetch: { url in
            asked.urls.append(url.absoluteString); return tile
        })
        let (d, e) = load(o, z: 19, x: 400, y: 800)      // inside z17 (100, 200)
        XCTAssertNil(e)
        XCTAssertEqual(asked.urls.count, 1)
        XCTAssertTrue(asked.urls.first?.contains("tile.opentopomap.org/17/100/200.png") == true, "\(asked.urls)")
        let img = try XCTUnwrap(d.flatMap(UIImage.init(data:)))
        XCTAssertEqual(img.size.width * img.scale, 256)
        XCTAssertNotNil(cache.readTile(TileKey(z: 17, x: 100, y: 200)))
    }

    // #18: the closest zoomed-out tile is used even many levels up (downloads stop at z15).
    func testOfflineFindsAZoomedOutTileManyLevelsUp() throws {
        let areas = store()
        try areas.writeTile(png(), for: TileKey(z: 10, x: 3, y: 5))
        let o = OfflineTileOverlay(areas: areas, cache: store(), fetch: { _ in throw URLError(.notConnectedToInternet) })
        let (d, e) = load(o, z: 16, x: 3 * 64 + 7, y: 5 * 64 + 9)   // 6 levels below z10 (3, 5)
        XCTAssertNil(e)
        let img = try XCTUnwrap(d.flatMap(UIImage.init(data:)))
        XCTAssertEqual(img.size.width * img.scale, 256)
    }

    func testOfflineWithNothingFailsAndStaysBlank() {
        let o = OfflineTileOverlay(areas: store(), cache: store(), fetch: { _ in throw URLError(.notConnectedToInternet) })
        let (d, e) = load(o, z: 13, x: 1, y: 1)
        XCTAssertNil(d)
        XCTAssertNotNil(e)
    }

    // #18: deep zoom tiles that share one server tile fetch it once, and all of them get a picture.
    func testDeepTilesShareOneFetchOfTheirServerTile() {
        final class Count: @unchecked Sendable {
            private let lock = NSLock(); private var n = 0
            func add() { lock.withLock { n += 1 } }
            var value: Int { lock.withLock { n } }
        }
        let asked = Count()
        let tile = png()
        let o = OfflineTileOverlay(areas: store(), cache: store(), fetch: { _ in
            asked.add()
            try await Task.sleep(nanoseconds: 200_000_000)   // slow network: all four wait at once
            return tile
        })
        let done = expectation(description: "tiles"); done.expectedFulfillmentCount = 4
        let got = Count()
        for (x, y) in [(400, 800), (401, 800), (400, 801), (403, 803)] {    // all inside z17 (100, 200)
            o.loadTile(at: MKTileOverlayPath(x: x, y: y, z: 19, contentScaleFactor: 1)) { d, _ in
                if d != nil { got.add() }
                done.fulfill()
            }
        }
        wait(for: [done], timeout: 3)
        XCTAssertEqual(asked.value, 1)
        XCTAssertEqual(got.value, 4)
    }

    // #18: a tile that failed online is reported, so the map asks for it again later.
    func testFailedOnlineLoadAsksForARetry() {
        let o = OfflineTileOverlay(areas: store(), cache: store(), fetch: { _ in throw URLError(.timedOut) })
        let asked = expectation(description: "retry asked")
        o.onLoadFailed = { asked.fulfill() }
        let (d, e) = load(o, z: 13, x: 1, y: 1)
        XCTAssertNil(d)
        XCTAssertNotNil(e)
        wait(for: [asked], timeout: 1)
    }

    // #16: the overlay serves deeper than the map can be pinched, plus the zoom MapKit adds on
    // 3x screens, so MapKit never runs out of topo tiles and draws its own map.
    func testOverlayServesPastTheDeepestUserZoom() {
        XCTAssertGreaterThanOrEqual(Double(OfflineTileOverlay.maxDisplayZoom), OfflineTileOverlay.maxUserZoom + 3)
        XCTAssertLessThanOrEqual(OfflineTileOverlay.maxDisplayZoom, TileMath.maxOnlineZoom + OfflineTileOverlay.overzoomLevels)
    }
}

@MainActor
final class EnvironmentTests: XCTestCase {
    func testTargetAndSettingsPersist() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wn-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = AppEnvironment(directory: dir)
        a.target = Coordinate(lat: 61, lon: 8)
        a.settings.deadBandDegrees = 18
        a.flags.safetyNoticeAccepted = true
        let b = AppEnvironment(directory: dir)
        XCTAssertEqual(b.target, Coordinate(lat: 61, lon: 8))
        XCTAssertEqual(b.settings.deadBandDegrees, 18)
        XCTAssertTrue(b.flags.safetyNoticeAccepted)
    }
}

// #26: the heading line's distances come from the map scale, which must not change when the map
// turns. The drawn line is a fixed share of the screen, so its labels must stay the same too.
@MainActor
final class MapScaleTests: XCTestCase {
    private func map(heading: Double) -> MKMapView {
        let m = MKMapView(frame: CGRect(x: 0, y: 0, width: 430, height: 932))   // a tall phone
        let cam = MKMapCamera(lookingAtCenter: CLLocationCoordinate2D(latitude: 61.5, longitude: 8.5),
                              fromDistance: 3000, pitch: 0, heading: heading)
        m.setCamera(cam, animated: false)
        m.layoutIfNeeded()
        return m
    }

    func testScaleDoesNotChangeWhenTheMapTurns() {
        let north = map(heading: 0).metresPerScreenPoint(atLatitude: 61.5)
        XCTAssertGreaterThan(north, 0)
        for h in [30.0, 45, 90, 135, 200, 270] {
            let turned = map(heading: h).metresPerScreenPoint(atLatitude: 61.5)
            XCTAssertEqual(turned, north, accuracy: north * 0.01, "heading \(h)")
        }
    }

    /// The old scale (the north-up box around the screen) grows as the map turns: this is the bug.
    func testOldScaleGrewWhenTheMapTurned() {
        func old(_ m: MKMapView) -> Double { m.visibleMapRect.size.width / Double(m.bounds.width) }
        XCTAssertGreaterThan(old(map(heading: 90)), old(map(heading: 0)) * 1.5)
    }
}
