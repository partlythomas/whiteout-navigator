// Covers: R1-R6 end to end (design section 13)
import Testing
import Foundation
@testable import WhiteoutCore

@Suite struct ReplayTests {
    /// 3 m/s toward a target 2 km north, starting 30 degrees off, then steering correctly.
    @Test func driftCorrectionEndsInArrival() {
        let goal = Coordinate(lat: 60.018, lon: 8)
        var pos = Coordinate(lat: 60, lon: 8)
        var samples: [Sample] = []
        var t = 0.0
        var course = 30.0
        while t < 1500 {
            if t > 120 { course = Geo.bearing(from: pos, to: goal) }
            let rad = course * .pi / 180
            pos = Coordinate(lat: pos.lat + 3 * cos(rad) / 111_195,
                             lon: pos.lon + 3 * sin(rad) / (111_195 * cos(pos.lat * .pi / 180)))
            samples.append(Sample(time: at(t), position: pos, speed: 3, course: course))
            t += 1
            if Geo.distance(pos, goal) < 20 { break }
        }
        let cues = SampleReplay.run(samples: samples, target: goal).map(\.cue)
        #expect(cues.contains { if case .turn(.left, _) = $0 { true } else { false } })
        #expect(cues.contains(.backOnCourse))
        #expect(cues.last == .targetReached)
        #expect(cues.filter { $0 == .arrived }.count == 1)
    }

    @Test func parsesGPX() {
        let gpx = """
        <gpx><trk><trkseg>
        <trkpt lat="60.0" lon="8.0"><time>2026-01-01T10:00:00Z</time></trkpt>
        <trkpt lat="60.0009" lon="8.0"><time>2026-01-01T10:00:30Z</time></trkpt>
        </trkseg></trk></gpx>
        """
        let s = SampleReplay.samples(fromGPX: Data(gpx.utf8))
        #expect(s.count == 2)
        #expect(near(s[1].speed, 100.0 / 30.0, 0.2))
        #expect(near(s[1].course ?? -1, 0, 0.5))
    }
}

// Covers: the debug simulation reaches every situation it claims to show.
@Suite struct SimulationScenarioTests {
    private let goal = Coordinate(lat: 61.5, lon: 8.5)

    private func run() -> [(SimulationScenario.Phase, Cue)] {
        var s = GuidanceSettings(); s.stillSignalEnabled = true; s.stillSignalSeconds = 10
        var e = GuidanceEngine()
        var out: [(SimulationScenario.Phase, Cue)] = []
        for step in SimulationScenario.make(to: goal, from: t0) {
            for c in e.process(step.sample, target: goal, settings: s) { out.append((step.phase, c)) }
        }
        return out
    }

    private func cues(in phase: SimulationScenario.Phase, _ log: [(SimulationScenario.Phase, Cue)]) -> [Cue] {
        log.filter { $0.0 == phase }.map(\.1)
    }

    @Test func everyPhaseHasItsCue() {
        let log = run()
        let has = { (p: SimulationScenario.Phase, f: (Cue) -> Bool) in cues(in: p, log).contains(where: f) }
        #expect(has(.driftRight) { $0 == .turn(.left, .small) })
        #expect(has(.correct1) { $0 == .backOnCourse })
        #expect(has(.overshootLeft) { $0 == .turn(.right, .medium) })
        #expect(has(.breakTurning) { $0 == .turn(.left, .large) })       // facing 100 deg right of it
        #expect(has(.breakTurning) { $0 == .standingStill })             // jitter did not reset it
        #expect(log.filter { $0.1 == .standingStill }.count == 1)        // once per stop
        // After the signal the break is quiet: no turn or on-course sounds until moving on.
        let i = log.firstIndex { $0.1 == .standingStill }!
        let quiet = log[(i + 1)...].prefix { $0.0 == .breakTurning || $0.0 == .compassDisturbed }
        #expect(!quiet.contains { c in
            switch c.1 { case .turn, .turnAround, .backOnCourse, .onCourseTick: return true; default: return false }
        })
        #expect(has(.compassDisturbed) { $0 == .directionUnreliable })
        #expect(has(.wrongWay) { $0 == .turnAround })
        #expect(has(.hardTurn) { $0 == .turn(.right, .large) })
        #expect(has(.gpsLost) { $0 == .signalLost })
        #expect(log.contains { $0.1 == .signalRestored })
        #expect(has(.poorAccuracy) { $0 == .lowAccuracy })
        #expect(log.contains { if case .distanceCall = $0.1 { true } else { false } })
        #expect(log.last?.1 == .targetReached)
        #expect(log.filter { $0.1 == .arrived }.count == 1)
    }

    @Test func noFalseAlarms() {
        let log = run()
        #expect(!cues(in: .breakTurning, log).contains(.turnAround))
        #expect(!cues(in: .onCourse, log).contains { if case .turn = $0 { true } else { false } })
        #expect(!log.contains { $0.0 != .gpsLost && $0.1 == .signalLost })
    }

    @Test func lengthIsReasonable() {
        let n = SimulationScenario.make(to: goal, from: t0).count
        #expect(n > 200 && n < 600)   // 2x playback: about 2 to 5 minutes
    }
}
