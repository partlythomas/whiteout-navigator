import MapKit
import UIKit
import WhiteoutCore

/// Reads tiles from disk only. A missing tile gives a transparent image, never a network call (R2.3).
final class OfflineTileOverlay: MKTileOverlay {
    private let store: OfflineTileStore

    static let transparent: Data = {
        let r = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256))
        return r.pngData { _ in }
    }()

    init(store: OfflineTileStore) {
        self.store = store
        super.init(urlTemplate: nil)
        canReplaceMapContent = true
        minimumZ = TileMath.minZoom
        maximumZ = TileMath.maxZoom
        tileSize = CGSize(width: 256, height: 256)
    }

    /// Tile bytes for a path, or the transparent placeholder.
    func tileData(z: Int, x: Int, y: Int) -> Data {
        store.readTile(TileKey(z: z, x: x, y: y)) ?? Self.transparent
    }

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        result(tileData(z: path.z, x: path.x, y: path.y), nil)
    }
}
