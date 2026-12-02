import Foundation

/// One GPS fix as Core Location reports it.
public struct LocationFix: Equatable, Sendable {
    public var coordinate: Coordinate
    public var horizontalAccuracy: Double   // metres; negative = invalid
    public var speed: Double                // m/s; negative = unknown
    public var course: Double?              // degrees true; nil = unknown
    public var timestamp: Date              // when the fix was measured

    public init(coordinate: Coordinate, horizontalAccuracy: Double, speed: Double,
                course: Double?, timestamp: Date) {
        self.coordinate = coordinate; self.horizontalAccuracy = horizontalAccuracy
        self.speed = speed; self.course = course; self.timestamp = timestamp
    }
}

/// Merges the latest fix and compass reading into a `Sample` (design section 8).
/// A fix older than `maxFixAge` is never re-sent as current: compass updates keep
/// arriving when GPS drops, and re-sending the old fix would hide the loss (R7.1).
public enum SampleCombiner {
    public static let maxFixAge = 2.0

    public static func sample(fix: LocationFix?, compassHeading: Double?, compassAccuracy: Double?,
                              now: Date) -> Sample {
        guard let f = fix, f.horizontalAccuracy >= 0, now.timeIntervalSince(f.timestamp) <= maxFixAge else {
            return Sample(time: now, position: nil, compassHeading: compassHeading, compassAccuracy: compassAccuracy)
        }
        return Sample(time: now, position: f.coordinate, horizontalAccuracy: f.horizontalAccuracy,
                      speed: f.speed, course: f.course,
                      compassHeading: compassHeading, compassAccuracy: compassAccuracy, fixTime: f.timestamp)
    }
}
