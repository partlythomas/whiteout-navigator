// Covers: R2.1-R2.5, R3.5, R4.2-R4.9, R5.3
import Testing
import Foundation
@testable import WhiteoutCore

private func tmpDir() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("wn-\(UUID().uuidString)")
}

@Suite struct TileMathTests {
    @Test func knownTiles() {
        #expect(TileMath.tileX(lon: 0, z: 1) == 1)
        #expect(TileMath.tileY(lat: 0, z: 1) == 1)
        #expect(TileMath.tileX(lon: -179.9, z: 1) == 0)
        #expect(TileMath.tileY(lat: 60, z: 0) == 0)
        #expect(TileMath.tileX(lon: 10.7522, z: 10) == 542)
    }
    @Test func countMatchesList() {
        let b = GeoBounds(south: 61.0, west: 8.0, north: 61.1, east: 8.2)
        #expect(TileMath.count(in: b) == TileMath.tiles(in: b).count)
        #expect(TileMath.count(in: b) > 0)
    }
    @Test func sizeAndLimit() {
        #expect(TileMath.estimatedBytes(tileCount: 100) == 2_000_000)
        // about 6 x 6 km at 61 N: allowed under OpenTopoMap's 250 detailed tiles
        let small = GeoBounds(south: 61.0, west: 8.0, north: 61.05, east: 8.1)
        #expect(TileMath.detailCount(in: small) <= TileMath.maxDetailTiles)
        #expect(TileMath.isAllowed(small))
        // about 22 x 20 km: too many detailed tiles
        let big = GeoBounds(south: 61.0, west: 8.0, north: 61.2, east: 8.4)
        #expect(!TileMath.isAllowed(big))
        // only overview zooms (10-12) never count
        #expect(TileMath.detailCount(in: big, maxZoom: 12) == 0)
        #expect(TileMath.isAllowed(big, maxZoom: 12))
        let huge = GeoBounds(south: 55, west: 0, north: 65, east: 20)
        #expect(!TileMath.isAllowed(huge))
    }
    @Test func limitCountsOnlyDetailTiles() {
        let few = (0..<250).map { TileKey(z: 13, x: $0, y: 0) } + (0..<500).map { TileKey(z: 11, x: $0, y: 0) }
        #expect(TileMath.isAllowed(few))
        #expect(!TileMath.isAllowed(few + [TileKey(z: 15, x: 0, y: 0)]))
    }
}

@Suite struct TileStoreTests {
    private let a = GeoBounds(south: 61.0, west: 8.0, north: 61.05, east: 8.1)
    private let b = GeoBounds(south: 61.02, west: 8.05, north: 61.08, east: 8.15)

    @Test func writeReadAndPath() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        let k = TileKey(z: 12, x: 1, y: 2)
        #expect(!s.hasTile(k))
        try s.writeTile(Data([1, 2, 3]), for: k)
        #expect(s.readTile(k) == Data([1, 2, 3]))
        #expect(s.tileURL(k).path.hasSuffix("Tiles/12/1/2.png"))
    }
    @Test func deleteKeepsSharedTiles() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        let areaA = OfflineArea(name: "A", bounds: a, minZoom: 10, maxZoom: 12, tileCount: 0)
        let areaB = OfflineArea(name: "B", bounds: b, minZoom: 10, maxZoom: 12, tileCount: 0)
        try s.save(areaA); try s.save(areaB)
        let ta = Set(TileMath.tiles(in: a, minZoom: 10, maxZoom: 12))
        let tb = Set(TileMath.tiles(in: b, minZoom: 10, maxZoom: 12))
        for k in ta.union(tb) { try s.writeTile(Data([0]), for: k) }
        try s.delete(areaA.id)
        #expect(s.areas().map(\.name) == ["B"])
        for k in tb { #expect(s.hasTile(k)) }
        for k in ta.subtracting(tb) { #expect(!s.hasTile(k)) }
    }
    @Test func coverage() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        try s.save(OfflineArea(name: "A", bounds: a, tileCount: 1))
        #expect(s.isCovered(Coordinate(lat: 61.02, lon: 8.05)))
        #expect(!s.isCovered(Coordinate(lat: 70, lon: 20)))
    }
}

@Suite struct DownloaderTests {
    private let small = GeoBounds(south: 61.0, west: 8.0, north: 61.01, east: 8.01)

    @Test func downloadsAllAndResumes() async throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        let d = TileDownloader(store: s, delayMillis: 0, fetch: { _ in Data(repeating: 7, count: 100) })
        let area = OfflineArea(name: "S", bounds: small, minZoom: 10, maxZoom: 12, tileCount: 0)
        let done = try await d.download(area)
        #expect(done.complete)
        #expect(done.bytes == done.tileCount * 100)
        #expect(s.areas().first?.complete == true)
        // second run fetches nothing: every tile is already on disk
        let d2 = TileDownloader(store: s, delayMillis: 0, fetch: { _ in throw URLError(.notConnectedToInternet) })
        let again = try await d2.download(area)
        #expect(again.complete && again.bytes == 0)
    }
    @Test func failedTilesMarkIncomplete() async throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        let d = TileDownloader(store: s, delayMillis: 0, retries: 2, fetch: { _ in throw URLError(.timedOut) })
        let area = OfflineArea(name: "S", bounds: small, minZoom: 10, maxZoom: 10, tileCount: 0)
        let r = try await d.download(area)
        #expect(!r.complete)
    }
    @Test func rejectsHugeAreas() async {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let d = TileDownloader(store: OfflineTileStore(root: dir), delayMillis: 0, fetch: { _ in Data() })
        let area = OfflineArea(name: "Big", bounds: GeoBounds(south: 55, west: 0, north: 65, east: 20), tileCount: 0)
        await #expect(throws: DownloadError.self) { try await d.download(area) }
    }
    @Test func urlTemplate() async {
        let dir = tmpDir()
        let d = TileDownloader(store: OfflineTileStore(root: dir))
        let u = await d.url(for: TileKey(z: 11, x: 5, y: 6))
        #expect(u?.absoluteString == "https://tile.opentopomap.org/11/5/6.png")
    }
}

@Suite struct SchedulerTests {
    @Test func priorityOrder() {
        var s = CueScheduler()
        s.submit(.onCourseTick, at: at(0))
        s.submit(.turn(.left, .small), at: at(0.5))
        s.submit(.signalLost, at: at(1))
        #expect(s.next(at: at(1), speechPlaying: false) == .signalLost)
        #expect(s.next(at: at(1), speechPlaying: false) == .turn(.left, .small))
        #expect(s.next(at: at(1), speechPlaying: false) == .onCourseTick)
        #expect(s.next(at: at(1), speechPlaying: false) == nil)
    }
    @Test func dropsStaleTones() {
        var s = CueScheduler()
        s.submit(.turn(.right, .large), at: at(0))
        #expect(s.next(at: at(3), speechPlaying: false) == nil)
    }
    @Test func holdsTonesWhileSpeaking() {
        var s = CueScheduler()
        s.submit(.turn(.right, .small), at: at(0))
        #expect(s.next(at: at(1), speechPlaying: true) == nil)
        #expect(s.next(at: at(1.5), speechPlaying: false) == .turn(.right, .small))
        s.submit(.turn(.right, .small), at: at(10))
        #expect(s.next(at: at(13), speechPlaying: true) == nil)
        #expect(s.next(at: at(13), speechPlaying: false) == nil)
    }
}

@Suite struct ToneTests {
    private func crossings(_ x: [Float]) -> Int {
        var n = 0
        for i in 1..<x.count where (x[i - 1] < 0) != (x[i] < 0) && x[i] != 0 { n += 1 }
        return n
    }
    @Test func frequencyAndDuration() {
        let spec = ToneSpec(pan: 0, segments: [ToneSegment(1000, millis: 100)])
        let x = ToneSynth.render(spec)
        #expect(x.count == 4410)
        #expect(abs(crossings(x) - 200) <= 4)
        #expect(x.max()! <= 1.0)
    }
    @Test func panAndRhythmDiffer() throws {
        let l = try #require(ToneSynth.spec(for: .turn(.left, .medium)))
        let r = try #require(ToneSynth.spec(for: .turn(.right, .medium)))
        #expect(l.pan == -1 && r.pan == 1)
        #expect(l.segments != r.segments)
        #expect(r.segments.count == l.segments.count + 1)
    }
    @Test func urgencySteps() throws {
        func hz(_ u: Urgency) throws -> Double { try #require(ToneSynth.spec(for: .turn(.left, u))).segments[0].startHz }
        #expect(try hz(.small) < hz(.medium) && hz(.medium) < hz(.large))
        func beeps(_ u: Urgency) throws -> Int { try #require(ToneSynth.spec(for: .turn(.left, u))).segments.count }
        #expect(try beeps(.small) == 1 && beeps(.medium) == 2 && beeps(.large) == 3)
    }
    @Test func monoGlideDirection() throws {
        let l = try #require(ToneSynth.spec(for: .turn(.left, .small), mono: true)).segments[0]
        let r = try #require(ToneSynth.spec(for: .turn(.right, .small), mono: true)).segments[0]
        #expect(l.endHz < l.startHz)
        #expect(r.endHz > r.startHz)
        #expect(ToneSynth.spec(for: .turn(.left, .small), mono: true)?.pan == 0)
    }
    @Test func everyToneCueHasASpec() {
        let cues: [Cue] = [.guidanceStarted, .guidanceStopped, .turnAround, .onCourseTick, .backOnCourse,
                           .standingStill,
                           .directionUnreliable, .signalLost, .signalRestored, .lowAccuracy, .arrived]
        for c in cues { #expect(ToneSynth.spec(for: c) != nil) }
        #expect(ToneSynth.spec(for: .speak("x")) == nil)
    }
}

@Suite struct DeviceLogicTests {
    @Test func headsetPresses() {
        var h = HeadsetPressDetector()
        #expect(h.press(at: at(0)) == .sayDirection)
        #expect(h.press(at: at(0.6)) == .stop)
        #expect(h.press(at: at(5)) == .sayDirection)
        #expect(h.press(at: at(7)) == .sayDirection)
    }
}
