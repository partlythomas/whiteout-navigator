import Foundation

public enum Side: Equatable, Sendable { case left, right }

/// small: dead band..30 deg, medium: 30..60 deg, large: 60 deg and over.
public enum Urgency: Equatable, Sendable { case small, medium, large }

public enum Cue: Equatable, Sendable {
    case guidanceStarted, guidanceStopped
    case turn(Side, Urgency)
    case turnAround
    case onCourseTick, backOnCourse
    case standingStill
    case directionUnreliable
    case signalLost, signalRestored, lowAccuracy
    case arrived
    case speak(String)
    /// Distance announcement, metres rounded to 10 (R6.1). Always spoken.
    case distanceCall(Int)
    /// Spoken after the arrival tone (R6.2). Always spoken.
    case targetReached
    /// Spoken once when within twice the arrival radius (R6.5). Always spoken.
    case nearTarget
}

/// One input tick for the engine. `position == nil` means "no fix".
public struct Sample: Equatable, Sendable {
    public var time: Date
    public var position: Coordinate?
    public var horizontalAccuracy: Double
    public var speed: Double
    public var course: Double?
    public var compassHeading: Double?
    public var compassAccuracy: Double?
    /// When the GPS fix in `position` was measured. Compass updates re-send the same fix, so the
    /// engine uses this to count distinct fixes. Nil means "a new fix at `time`".
    public var fixTime: Date?

    public init(time: Date, position: Coordinate?, horizontalAccuracy: Double = 5,
                speed: Double = 1.5, course: Double? = nil,
                compassHeading: Double? = nil, compassAccuracy: Double? = nil, fixTime: Date? = nil) {
        self.time = time; self.position = position
        self.horizontalAccuracy = horizontalAccuracy; self.speed = speed
        self.course = course; self.compassHeading = compassHeading
        self.compassAccuracy = compassAccuracy; self.fixTime = fixTime
    }
}
