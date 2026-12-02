// Covers: R1.2, R4.1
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
}
