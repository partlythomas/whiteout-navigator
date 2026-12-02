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
        #expect(cues.last == .speak("Target reached"))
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
