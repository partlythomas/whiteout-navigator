// Covers: R1.6, R7.5, R8.5
import Testing
import Foundation
@testable import WhiteoutCore

@Suite struct PersistenceTests {
    private func tmp() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("wn-\(UUID().uuidString)")
    }
    @Test func roundTripAll() throws {
        let dir = tmp(); defer { try? FileManager.default.removeItem(at: dir) }
        let st = AppStorage(directory: dir)
        try st.target.save(Coordinate(lat: 61, lon: 8.5))
        var s = GuidanceSettings(); s.deadBandDegrees = 15
        try st.settings.save(s)
        var f = AppFlags(); f.safetyNoticeAccepted = true
        try st.flags.save(f)
        let again = AppStorage(directory: dir)
        #expect(again.target.load(default: nil) == Coordinate(lat: 61, lon: 8.5))
        #expect(again.settings.load(default: GuidanceSettings()).deadBandDegrees == 15)
        #expect(again.flags.load(default: AppFlags()).safetyNoticeAccepted)
    }
    @Test func missingFileGivesDefault() {
        let st = AppStorage(directory: tmp())
        #expect(st.settings.load(default: GuidanceSettings()) == GuidanceSettings())
        #expect(st.target.load(default: nil) == nil)
    }
    @Test func corruptFileGivesDefault() throws {
        let dir = tmp(); defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let st = AppStorage(directory: dir)
        try Data("not json".utf8).write(to: dir.appendingPathComponent("settings.json"))
        #expect(st.settings.load(default: GuidanceSettings()) == GuidanceSettings())
    }
}
