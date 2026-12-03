import Foundation

/// A WGS84 coordinate in degrees.
public struct Coordinate: Codable, Equatable, Sendable {
    public var lat: Double
    public var lon: Double
    public init(lat: Double, lon: Double) { self.lat = lat; self.lon = lon }
}

public enum Geo {
    static let earthRadius = 6_371_008.8

    /// Great-circle distance in metres (haversine).
    public static func distance(_ a: Coordinate, _ b: Coordinate) -> Double {
        let p1 = a.lat * .pi / 180, p2 = b.lat * .pi / 180
        let dp = p2 - p1
        let dl = (b.lon - a.lon) * .pi / 180
        let h = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * earthRadius * asin(min(1, sqrt(h)))
    }

    /// Initial bearing from a to b in degrees, [0, 360).
    public static func bearing(from a: Coordinate, to b: Coordinate) -> Double {
        let p1 = a.lat * .pi / 180, p2 = b.lat * .pi / 180
        let dl = (b.lon - a.lon) * .pi / 180
        let y = sin(dl) * cos(p2)
        let x = cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl)
        return normalize360(atan2(y, x) * 180 / .pi)
    }

    /// The point reached by travelling `metres` from `a` along `bearing` degrees (great circle).
    public static func destination(from a: Coordinate, bearing: Double, metres: Double) -> Coordinate {
        let d = metres / earthRadius, b = bearing * .pi / 180
        let p1 = a.lat * .pi / 180, l1 = a.lon * .pi / 180
        let p2 = asin(sin(p1) * cos(d) + cos(p1) * sin(d) * cos(b))
        let l2 = l1 + atan2(sin(b) * sin(d) * cos(p1), cos(d) - sin(p1) * sin(p2))
        return Coordinate(lat: p2 * 180 / .pi, lon: (l2 * 180 / .pi + 540).truncatingRemainder(dividingBy: 360) - 180)
    }

    /// Signed angle (-180, 180] from heading to bearing. Negative = target on the left.
    public static func courseError(heading: Double, bearing: Double) -> Double {
        var d = (bearing - heading).truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 }
        if d <= -180 { d += 360 }
        return d
    }

    /// True when a line drawn from `drawn` would visibly miss `now` on the map: they are more
    /// than half a screen point apart at this zoom. Map lines start at the position marker (#15).
    public static func lineStartMoved(from drawn: Coordinate, to now: Coordinate, metresPerPoint: Double) -> Bool {
        distance(drawn, now) > metresPerPoint * 0.5
    }

    public static func normalize360(_ d: Double) -> Double {
        let r = d.truncatingRemainder(dividingBy: 360)
        return r < 0 ? r + 360 : r
    }
}
