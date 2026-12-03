// Covers: R1.2, R4.1
import Foundation
import Testing
@testable import WhiteoutCore

func near(_ a: Double, _ b: Double, _ tol: Double) -> Bool { abs(a - b) <= tol }

@Suite struct GeoTests {
    @Test func distanceOsloToBergen() {
        let oslo = Coordinate(lat: 59.9139, lon: 10.7522)
        let bergen = Coordinate(lat: 60.3913, lon: 5.3221)
        #expect(near(Geo.distance(oslo, bergen), 305_000, 3_000))
    }
    @Test func distanceZero() {
        let c = Coordinate(lat: 61, lon: 8)
        #expect(near(Geo.distance(c, c), 0, 0.001))
    }
    @Test func bearingCardinal() {
        let o = Coordinate(lat: 60, lon: 8)
        #expect(near(Geo.bearing(from: o, to: Coordinate(lat: 61, lon: 8)), 0, 0.01))
        #expect(near(Geo.bearing(from: o, to: Coordinate(lat: 59, lon: 8)), 180, 0.01))
        #expect(near(Geo.bearing(from: o, to: Coordinate(lat: 60, lon: 9)), 90, 0.5))
        #expect(near(Geo.bearing(from: o, to: Coordinate(lat: 60, lon: 7)), 270, 0.5))
    }
    @Test func courseErrorWrap() {
        #expect(near(Geo.courseError(heading: 350, bearing: 10), 20, 1e-9))
        #expect(near(Geo.courseError(heading: 10, bearing: 350), -20, 1e-9))
        #expect(near(Geo.courseError(heading: 0, bearing: 180), 180, 1e-9))
        #expect(near(Geo.courseError(heading: 90, bearing: 90), 0, 1e-9))
    }
    @Test func destinationRoundTrip() {
        let o = Coordinate(lat: 61, lon: 8)
        for b in [0.0, 45, 90, 180, 270, 359] {
            let d = Geo.destination(from: o, bearing: b, metres: 2000)
            #expect(near(Geo.distance(o, d), 2000, 1))
            #expect(near(Geo.courseError(heading: Geo.bearing(from: o, to: d), bearing: b), 0, 0.05))
        }
    }
    @Test func headingLineSettingOldFiles() throws {
        let old = try JSONDecoder().decode(GuidanceSettings.self, from: Data("{}".utf8))
        #expect(old.headingLineEnabled == true)
    }
    @Test func distanceUnits() {
        #expect(Language.english.formatDistance(340, units: .metric) == "340 m")
        #expect(Language.english.formatDistance(1450, units: .metric) == "1.45 km")
        #expect(Language.norwegian.formatDistance(1450, units: .metric) == "1,45 km")
        #expect(Language.english.formatDistance(100, units: .imperial) == "328 ft")
        #expect(Language.english.formatDistance(1609.344, units: .imperial) == "1.00 mi")
    }
    // #15: at 1 m per point a 3 m move is visible, so the line must be redrawn from the
    // marker; the old rule waited for about 10 m. Zoomed out (20 m per point) it is not.
    @Test func lineStartMovedFollowsTheZoom() {
        let a = Coordinate(lat: 61.5, lon: 8.5)
        let b = Geo.destination(from: a, bearing: 45, metres: 3)
        #expect(Geo.lineStartMoved(from: a, to: b, metresPerPoint: 1))
        #expect(!Geo.lineStartMoved(from: a, to: b, metresPerPoint: 20))
        #expect(!Geo.lineStartMoved(from: a, to: a, metresPerPoint: 0.1))
    }
}
