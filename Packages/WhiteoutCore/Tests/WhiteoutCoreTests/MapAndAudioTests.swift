// Covers: R2.1-R2.5, R4.2-R4.9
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
        try s.save(OfflineArea(name: "A", bounds: a, tileCount: 1, complete: true))
        #expect(s.isCovered(Coordinate(lat: 61.02, lon: 8.05)))
        #expect(!s.isCovered(Coordinate(lat: 70, lon: 20)))
    }
    @Test func incompleteAreaIsNotCovered() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        try s.save(OfflineArea(name: "Half", bounds: a, tileCount: 1, complete: false))
        #expect(!s.isCovered(Coordinate(lat: 61.02, lon: 8.05)))
    }
}

@Suite struct DownloaderTests {
    private let small = GeoBounds(south: 61.0, west: 8.0, north: 61.01, east: 8.01)

    @Test func downloadsAllAndResumes() async throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data(repeating: 7, count: 92)
        let d = TileDownloader(store: s, delayMillis: 0, fetch: { _ in png })
        let area = OfflineArea(name: "S", bounds: small, minZoom: 10, maxZoom: 12, tileCount: 0)
        let done = try await d.download(area)
        #expect(done.complete)
        #expect(done.bytes == done.tileCount * 100)
        #expect(s.areas().first?.complete == true)
        // second run fetches nothing: every tile is already on disk
        let d2 = TileDownloader(store: s, delayMillis: 0, fetch: { _ in throw URLError(.notConnectedToInternet) })
        let again = try await d2.download(area)
        #expect(again.complete && again.bytes == done.bytes)   // nothing fetched, full size kept
        #expect(again.id == area.id && s.areas().count == 1)   // same record, no duplicate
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
    @Test func safetyBeatsSpeechSoArrivalToneComesFirst() {
        var s = CueScheduler()
        s.submit(.arrived, at: at(0))
        s.submit(.targetReached, at: at(0))
        #expect(s.next(at: at(0), speechPlaying: false) == .arrived)
        #expect(s.next(at: at(0), speechPlaying: false) == .targetReached)
        s.submit(.distanceCall(400), at: at(1)); s.submit(.signalLost, at: at(1))
        #expect(s.next(at: at(1), speechPlaying: false) == .signalLost)
    }
    @Test func safetySurvivesLongSpeech() {
        var s = CueScheduler()
        s.submit(.signalLost, at: at(0))
        #expect(s.next(at: at(5), speechPlaying: true) == nil)     // waits for speech to end ...
        #expect(s.next(at: at(6), speechPlaying: false) == .signalLost)   // ... and is not dropped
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


// Covers: R7.1 (stale fixes never re-sent), R2.6 (only real images cached, cache bounded)
@Suite struct ReviewFixTests {
    private func fix(_ t: Double) -> LocationFix {
        LocationFix(coordinate: start, horizontalAccuracy: 5, speed: 2, course: 0, timestamp: at(t))
    }
    @Test func compassUpdatesDoNotResendAnOldFix() {
        #expect(SampleCombiner.sample(fix: fix(0), compassHeading: 10, compassAccuracy: 5, now: at(1)).position == start)
        let s = SampleCombiner.sample(fix: fix(0), compassHeading: 10, compassAccuracy: 5, now: at(3))
        #expect(s.position == nil)
        #expect(s.compassHeading == 10)
        #expect(SampleCombiner.sample(fix: nil, compassHeading: nil, compassAccuracy: nil, now: at(0)).position == nil)
    }
    @Test func signalLostFiresWhileTheCompassKeepsUpdating() {
        // GPS stops after t=0; compass callbacks keep coming 4 times a second
        var e = GuidanceEngine()
        var lost = false
        for i in 0...(20 * 4) {
            let now = at(Double(i) / 4)
            let s = SampleCombiner.sample(fix: fix(0), compassHeading: Double(i % 20), compassAccuracy: 5, now: now)
            lost = lost || e.process(s, target: target, settings: GuidanceSettings()).contains(.signalLost)
        }
        #expect(lost)
    }
    @Test func onlyImagesCountAsTiles() {
        #expect(OfflineTileStore.isImage(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0])))
        #expect(OfflineTileStore.isImage(Data([0xFF, 0xD8, 0xFF, 0xE0])))
        #expect(!OfflineTileStore.isImage(Data("<html>Log in to Wi-Fi</html>".utf8)))
        #expect(!OfflineTileStore.isImage(Data()))
    }
    @Test func captivePortalPageMarksTileFailed() async throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        let d = TileDownloader(store: s, delayMillis: 0, retries: 1, fetch: { _ in Data("<html>portal</html>".utf8) })
        let area = OfflineArea(name: "S", bounds: GeoBounds(south: 61.0, west: 8.0, north: 61.01, east: 8.01),
                               minZoom: 10, maxZoom: 10, tileCount: 0)
        let r = try await d.download(area)
        #expect(!r.complete)
        #expect(!s.hasTile(TileKey(z: 10, x: TileMath.tileX(lon: 8.005, z: 10), y: TileMath.tileY(lat: 61.005, z: 10))))
    }
    @Test func pruneRemovesOldAndExtraTiles() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        for i in 0..<10 {
            let k = TileKey(z: 14, x: i, y: 0)
            try s.writeTile(Data([UInt8(i)]), for: k)
            // tile i was last used i days ago
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-Double(i) * 86_400)],
                                                  ofItemAtPath: s.tileURL(k).path)
        }
        // older than 7.5 days: tiles 8 and 9 go; then keep the newest 5 of the rest
        #expect(s.prune(maxTiles: 5, maxAge: 7.5 * 86_400) == 5)
        for i in 0..<5 { #expect(s.hasTile(TileKey(z: 14, x: i, y: 0))) }
        for i in 5..<10 { #expect(!s.hasTile(TileKey(z: 14, x: i, y: 0))) }
    }
}

// Covers: R6.2 (arrival counts distinct GPS fixes, not samples)
@Suite struct DistinctFixTests {
    private let near = Coordinate(lat: 60.009 - 11 / 111_195, lon: 8)   // 11 m from `target`

    private func sample(fixAt f: Double, now: Double, heading: Double = 0) -> Sample {
        SampleCombiner.sample(
            fix: LocationFix(coordinate: near, horizontalAccuracy: 5, speed: 2, course: 0, timestamp: at(f)),
            compassHeading: heading, compassAccuracy: 5, now: at(now))
    }

    @Test func compassUpdatesOfTheSameFixDoNotArrive() {
        var e = GuidanceEngine()
        // one fix at t=0, then three compass updates re-sending it within 2 s
        for (i, now) in [0.0, 0.3, 0.9, 1.6].enumerated() {
            let c = e.process(sample(fixAt: 0, now: now, heading: Double(i * 10)), target: target,
                              settings: GuidanceSettings())
            #expect(!c.contains(.arrived))
        }
        #expect(!e.arrived)
        // a second, newer fix inside the radius: now it is two distinct fixes
        #expect(e.process(sample(fixAt: 1, now: 1.8), target: target, settings: GuidanceSettings()).contains(.arrived))
    }

    @Test func plainSamplesStillCountAsNewFixes() {
        // samples without fixTime (tests, simulation) are each a new fix at their own time
        var e = GuidanceEngine()
        let a = Sample(time: at(0), position: near, speed: 2, course: 0)
        let b = Sample(time: at(1), position: near, speed: 2, course: 0)
        #expect(!e.process(a, target: target, settings: GuidanceSettings()).contains(.arrived))
        #expect(e.process(b, target: target, settings: GuidanceSettings()).contains(.arrived))
    }
}

// Covers: R6.2, R6.5 (arrival in normal GPS conditions, "nearly there"), R11.3 (voice fallback),
// R2.4 (deleting an area while it downloads)
@Suite struct ThirdReviewTests {
    private func near(_ m: Double) -> Coordinate { Coordinate(lat: 60.009 - m / 111_195, lon: 8) }
    private func fix(_ t: Double, _ p: Coordinate, acc: Double) -> Sample {
        Sample(time: at(t), position: p, horizontalAccuracy: acc, speed: 2, course: 0)
    }

    @Test func arrivesWith30mAccuracyAnd25mRadius() {
        var e = GuidanceEngine()
        _ = e.process(fix(0, near(11), acc: 30), target: target, settings: GuidanceSettings())
        #expect(e.process(fix(1, near(11), acc: 30), target: target, settings: GuidanceSettings()) == [.arrived, .targetReached])
    }
    @Test func largeRadiusUsesItsOwnAccuracyLimit() {
        var s = GuidanceSettings(); s.arrivalRadiusMetres = 40
        var e = GuidanceEngine()
        _ = e.process(fix(0, near(20), acc: 38), target: target, settings: s)
        #expect(e.process(fix(1, near(20), acc: 38), target: target, settings: s).contains(.arrived))
    }
    @Test func nearTargetOnceThenReArmed() {
        var e = GuidanceEngine()
        var times: [Int] = []
        // radius 25: 2x = 50 m, re-armed beyond 75 m
        let path: [Double] = [200, 60, 45, 40, 90, 45, 30]
        for (t, m) in path.enumerated()
        where e.process(fix(Double(t), near(m), acc: 5), target: target, settings: GuidanceSettings()).contains(.nearTarget) {
            times.append(t)
        }
        #expect(times == [2, 5])
        #expect(SpeechText.text(for: .nearTarget, error: nil, language: .norwegian) == "Nesten fremme")
        #expect(SpeechText.spoken(.nearTarget, style: .tones, error: nil, language: .english) == "Nearly there")
    }
    @Test func speechFallsBackToEnglishWithoutANorwegianVoice() {
        #expect(SpeechText.speechLanguage(for: .norwegian, hasVoice: { _ in false }) == .english)
        #expect(SpeechText.speechLanguage(for: .norwegian, hasVoice: { $0 == "nb-NO" }) == .norwegian)
        #expect(SpeechText.speechLanguage(for: .english, hasVoice: { _ in true }) == .english)
    }
    @Test func deletingAnAreaWhileItDownloadsDoesNotBringItBack() async throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1])
        let area = OfflineArea(name: "D", bounds: GeoBounds(south: 61.0, west: 8.0, north: 61.05, east: 8.1),
                               minZoom: 10, maxZoom: 12, tileCount: 0)
        let id = area.id
        let d = TileDownloader(store: s, delayMillis: 0, fetch: { _ in
            try? s.delete(id)          // the user deletes it mid-download
            return png
        })
        await #expect(throws: DownloadError.self) { try await d.download(area) }
        #expect(!s.exists(id))
        #expect(s.areas().isEmpty)
    }
    @Test func saveOnlyIfPresentNeverResurrects() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        let a = OfflineArea(name: "A", bounds: GeoBounds(south: 61, west: 8, north: 61.01, east: 8.01), tileCount: 1)
        #expect(try !s.save(a, onlyIfPresent: true))
        #expect(s.areas().isEmpty)
        try s.save(a)
        var b = a; b.complete = true
        #expect(try s.save(b, onlyIfPresent: true))
        #expect(s.areas().first?.complete == true)
    }
}

// Covers: R1.1 (last map area), R4.9 (mono outputs), R2.2 (cancel a download)
@Suite struct FollowUpIssueTests {
    @Test func mapRegionIsSavedAndRestored() throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = AppStorage(directory: dir)
        #expect(s.mapRegion.load(default: nil) == nil)          // first launch: nothing saved
        let r = MapRegion(centerLat: 62.1, centerLon: 9.3, spanLat: 0.05, spanLon: 0.08)
        try s.mapRegion.save(r)
        #expect(AppStorage(directory: dir).mapRegion.load(default: nil) == r)
    }
    @Test func mapRegionClampsBadValues() {
        let bad = MapRegion(centerLat: 120, centerLon: -500, spanLat: 0, spanLon: 999).clamped()
        #expect(bad.centerLat == 85 && bad.centerLon == -180)
        #expect(bad.spanLat > 0 && bad.spanLon == 180)
        let b = MapRegion(centerLat: 61, centerLon: 8, spanLat: 0.2, spanLon: 0.4).bounds
        #expect(near(b.south, 60.9, 1e-9) && near(b.north, 61.1, 1e-9))
        #expect(near(b.west, 7.8, 1e-9) && near(b.east, 8.2, 1e-9))
    }
    @Test func monoDetection() {
        let stereo = AudioOutput(isHandsFree: false, channelCount: 2)
        let one = AudioOutput(isHandsFree: false, channelCount: 1)
        let hfp = AudioOutput(isHandsFree: true, channelCount: 2)
        let unknown = AudioOutput(isHandsFree: false, channelCount: nil)
        #expect(!AudioOutput.isMono([stereo]))
        #expect(AudioOutput.isMono([one]))                    // a single AirPod, a mono speaker
        #expect(AudioOutput.isMono([hfp]))                    // hands-free is mono whatever it reports
        #expect(!AudioOutput.isMono([one, stereo]))           // something can still pan
        #expect(!AudioOutput.isMono([unknown]))               // nothing reported: assume stereo
        #expect(AudioOutput.isMono([one, unknown]))
        #expect(!AudioOutput.isMono([]))
    }
    @Test func cancelStopsTheDownloadAndRemovesTheArea() async throws {
        let dir = tmpDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let s = OfflineTileStore(root: dir)
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1])
        let area = OfflineArea(name: "C", bounds: GeoBounds(south: 61.0, west: 8.0, north: 61.05, east: 8.1),
                               minZoom: 10, maxZoom: 12, tileCount: 0)
        let d = TileDownloader(store: s, delayMillis: 0, fetch: { _ in
            try await Task.sleep(nanoseconds: 30_000_000)       // a slow tile server
            return png
        })
        let run = Task { try await d.download(area) }
        try await Task.sleep(nanoseconds: 50_000_000)
        await d.cancel()
        await #expect(throws: DownloadError.cancelled) { try await run.value }
        #expect(!s.exists(area.id))
    }
}
