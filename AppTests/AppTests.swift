// Covers: R2.3 (overlay never uses the network), R1.6 / R8.5 (environment persistence)
import XCTest
import WhiteoutCore
@testable import WhiteoutNavigator

final class OfflineOverlayTests: XCTestCase {
    private func tmp() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("wn-\(UUID().uuidString)")
    }

    func testReturnsStoredTileAndPlaceholderOnMiss() throws {
        let dir = tmp(); defer { try? FileManager.default.removeItem(at: dir) }
        let store = OfflineTileStore(root: dir)
        try store.writeTile(Data([9, 9, 9]), for: TileKey(z: 12, x: 3, y: 4))
        let o = OfflineTileOverlay(store: store)
        XCTAssertEqual(o.tileData(z: 12, x: 3, y: 4), Data([9, 9, 9]))
        XCTAssertEqual(o.tileData(z: 12, x: 9, y: 9), OfflineTileOverlay.transparent)
        XCTAssertFalse(OfflineTileOverlay.transparent.isEmpty)
        XCTAssertEqual(o.minimumZ, 10)
        XCTAssertEqual(o.maximumZ, 15)
        XCTAssertTrue(o.canReplaceMapContent)
    }

    func testTileLoadUsesNoNetworkCallback() throws {
        let dir = tmp(); defer { try? FileManager.default.removeItem(at: dir) }
        let o = OfflineTileOverlay(store: OfflineTileStore(root: dir))
        let done = expectation(description: "loaded")
        o.loadTile(at: MKTileOverlayPath(x: 1, y: 1, z: 11, contentScaleFactor: 1)) { data, err in
            XCTAssertNotNil(data); XCTAssertNil(err); done.fulfill()
        }
        wait(for: [done], timeout: 1)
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

import MapKit
