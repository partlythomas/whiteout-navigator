import Foundation

/// Pure state machine: feed samples, get cues. No platform imports.
public struct GuidanceEngine {
    // Tunables (design section 6)
    static let staleFixSeconds = 15.0
    static let maxAccuracy = 50.0
    static let minCourseSpeed = 0.5
    static let maxCompassError = 25.0
    static let hysteresis = 2.0
    static let tickSeconds = 4.0            // on-course tick interval in the dead band
    static let deviationHoldSeconds = 2.0   // off course this long before the first turn cue (#37)
    static let turnAroundDegrees = 150.0
    static let smoothing = 0.5
    static let stillRadius = 10.0      // metres
    static let stillRadiusMax = 25.0   // metres, when GPS accuracy is poor
    static let stillMaxSpeed = 0.8     // m/s; walking is about 1.3, GPS jitter while standing stays below
    static let stillAnchorFixes = 3    // fixes averaged into the still anchor before it is fixed in place
    static let signalLostRepeatSeconds = 30.0
    static let arrivalFixes = 2        // consecutive accurate fixes inside the radius
    static let arrivalAccuracyFloor = 30.0   // metres: accuracy always accepted for arrival
    private var nearAnnounced = false

    private var started: Date?
    private var lastFixTime: Date?
    private var signalLost = false
    private var lastSignalLostCue: Date?
    private var insideCount = 0
    private var lastFixStamp: Date?
    private var lastLowAccuracy: Date?
    private var lastUnreliable: Date?
    private var lastBucket: Int?
    private var inDeadBand = true
    private var deviationSince: Date?   // first sample outside the dead band, not yet confirmed
    private var lastTurnCue: Date?
    private var lastTick: Date?
    private var corrected = false   // a turn cue played since guidance last left the dead band
    private var smoothX: Double?
    private var smoothY = 0.0
    private var stillSince: Date?
    private var stillAnchor: Coordinate?
    private var stillCount = 0
    private var stillAnnounced = false   // the standing-still signal played for this stop
    public private(set) var arrived = false

    public init() {}

    /// `onScreen`: whether the app is on screen (phone in hand). Only then may the compass drive
    /// course cues, and only then do they keep playing while standing still: in a pocket the
    /// phone does not point where the skier faces, and putting it away swings the compass.
    /// GPS course (when moving) is used either way.
    public mutating func process(_ s: Sample, target: Coordinate,
                                 settings rawSettings: GuidanceSettings,
                                 onScreen: Bool = true) -> [Cue] {
        if arrived { return [] }
        let settings = rawSettings.clamped()
        let now = s.time
        if started == nil { started = now; lastFixTime = now }
        var cues: [Cue] = []

        // 1. Signal handling (R7.1, R7.2): warn after 15 s without a fix, and keep reminding
        // every 30 s while it lasts, so silence never looks like "still fine".
        guard let pos = s.position else {
            if now.timeIntervalSince(lastFixTime ?? now) > Self.staleFixSeconds,
               !signalLost || Self.due(lastSignalLostCue, now, Self.signalLostRepeatSeconds) {
                signalLost = true
                lastSignalLostCue = now
                cues.append(.signalLost)
            }
            return cues
        }
        lastFixTime = now
        if signalLost { signalLost = false; cues.append(.signalRestored) }
        // Is this a new GPS fix, or the same fix re-sent with a compass update?
        let fixStamp = s.fixTime ?? s.time
        let newFix = lastFixStamp.map { fixStamp > $0 } ?? true
        if newFix { lastFixStamp = fixStamp }

        // 2. Accuracy (R7.3)
        if s.horizontalAccuracy > Self.maxAccuracy {
            if lastLowAccuracy.map({ now.timeIntervalSince($0) >= 60 }) ?? true {
                lastLowAccuracy = now
                cues.append(.lowAccuracy)
            }
            return cues
        }

        // 3. Arrival (R6.2, R6.3): two distinct fixes in a row inside the radius, each accurate to
        // within the radius, so one jumpy fix cannot end navigation while the skier is still far off.
        // A compass update re-sends the same fix; it must not count as a second one.
        let dist = Geo.distance(pos, target)
        let radius = settings.arrivalRadiusMetres
        // Accuracy is good enough when it is within the radius, or within 30 m for small radii:
        // under trees or in a whiteout 15-30 m is normal, and refusing it would mean never arriving.
        if dist <= radius, s.horizontalAccuracy <= max(radius, Self.arrivalAccuracyFloor) {
            if newFix { insideCount += 1 }
            if insideCount >= Self.arrivalFixes {
                arrived = true
                cues.append(.arrived)
                cues.append(.targetReached)
                return cues
            }
        } else {
            insideCount = 0
        }

        // 3b. Nearly there (R6.5): once within twice the radius, so the last metres are not
        // turn cues alone. Re-armed after moving more than three radii away.
        if dist <= 2 * radius, !nearAnnounced {
            nearAnnounced = true
            cues.append(.nearTarget)
        } else if dist > 3 * radius {
            nearAnnounced = false
        }

        // 4. Distance announcements (R6.1)
        if let interval = settings.distanceAnnounceMetres {
            let bucket = Int(dist / Double(interval))
            if let last = lastBucket, bucket < last {
                cues.append(.distanceCall(SpeechText.roundedMetres(dist)))
            }
            if lastBucket == nil || bucket < lastBucket! { lastBucket = bucket }
            else if bucket > lastBucket! + 1 { lastBucket = bucket } // moved away: re-arm
        }

        // 4b. Standing-still signal (R5.5), tolerant of GPS jitter: "still" means staying within
        // `stillRadius` of an anchor point (widened to the GPS accuracy, capped) at a low speed.
        // Only leaving that circle resets the timer, so jumpy positions and speed spikes do not.
        let stillR = min(Self.stillRadiusMax, max(Self.stillRadius, s.horizontalAccuracy))
        if let a = stillAnchor, Geo.distance(a, pos) <= stillR {
            // The anchor is the average of the first few positions, so one jittery first fix
            // does not push later fixes outside the circle. After that it stays put: an anchor
            // that kept averaging would follow a slowly moving skier, who then never leaves
            // the circle (#36). Only new fixes count.
            if newFix, stillCount < Self.stillAnchorFixes {
                stillCount += 1
                let n = Double(stillCount)
                stillAnchor = Coordinate(lat: a.lat + (pos.lat - a.lat) / n, lon: a.lon + (pos.lon - a.lon) / n)
            }
            // The signal plays once per stop, after the set interval. Guidance then stays quiet
            // until the skier moves on and leaves the circle.
            if settings.stillSignalEnabled, !stillAnnounced, s.speed < Self.stillMaxSpeed,
               Self.due(stillSince, now, Double(settings.stillSignalSeconds)) {
                stillAnnounced = true
                cues.append(.standingStill)
            }
        } else {
            stillAnchor = pos
            stillCount = 1
            stillSince = now
            stillAnnounced = false
        }

        // 5. Heading source (R5)
        guard let rawHeading = Self.heading(for: s, compass: onScreen) else {
            // Without the compass in use there is nothing unreliable to report: just stay quiet.
            if onScreen, lastUnreliable.map({ now.timeIntervalSince($0) >= 30 }) ?? true {
                lastUnreliable = now
                cues.append(.directionUnreliable)
            }
            return cues
        }

        // 6. Smooth the heading on the unit circle (avoids 359 -> 1 artefacts)
        let firstHeading = smoothX == nil
        let r = rawHeading * .pi / 180
        if let sx = smoothX {
            smoothX = Self.smoothing * sin(r) + (1 - Self.smoothing) * sx
            smoothY = Self.smoothing * cos(r) + (1 - Self.smoothing) * smoothY
        } else {
            smoothX = sin(r); smoothY = cos(r)
        }
        let heading = Geo.normalize360(atan2(smoothX!, smoothY) * 180 / .pi)
        let err = Geo.courseError(heading: heading, bearing: Geo.bearing(from: pos, to: target))
        let a = abs(err)
        let band = settings.deadBandDegrees

        // Hysteresis (R4.5)
        var backOnCourse = false
        if inDeadBand {
            // A deviation must last `deviationHoldSeconds` before guidance leaves the dead band,
            // so a short GPS-jitter blip plays nothing. The first heading of a session is exempt:
            // a skier who starts off course is told at once.
            if a > band {
                let since = deviationSince ?? now
                deviationSince = since
                if firstHeading || now.timeIntervalSince(since) >= Self.deviationHoldSeconds {
                    inDeadBand = false
                    deviationSince = nil
                }
            } else {
                deviationSince = nil
            }
        } else if a <= max(0, band - Self.hysteresis) {
            inDeadBand = true
            backOnCourse = true
        }

        // A break (the standing-still signal has played) with the phone put away is quiet:
        // course cues start again once the skier leaves the still circle. With the app on
        // screen the skier is aiming with the phone, so they keep playing.
        if stillAnnounced, !onScreen { return cues }

        // 7. Cues (R4.2 - R4.7)
        if inDeadBand {
            if backOnCourse, corrected {
                // "Back on course" confirms a correction, so it plays only after a turn cue (#38).
                corrected = false
                cues.append(.backOnCourse)
                lastTick = now
            } else if lastTick.map({ now.timeIntervalSince($0) >= Self.tickSeconds }) ?? true {
                lastTick = now
                cues.append(.onCourseTick)
            }
        } else if a > Self.turnAroundDegrees {
            if Self.due(lastTurnCue, now, 3.0) { lastTurnCue = now; corrected = true; cues.append(.turnAround) }
        } else {
            let urgency: Urgency = a < 30 ? .small : (a < 60 ? .medium : .large)
            let gap: Double = urgency == .small ? 2.5 : (urgency == .medium ? 1.5 : 0.8)
            if Self.due(lastTurnCue, now, gap) {
                lastTurnCue = now
                corrected = true
                cues.append(.turn(err < 0 ? .left : .right, urgency))
            }
        }
        return cues
    }

    /// Text for the "Say direction" control (R5.3). Ignores cooldowns, keeps no state.
    public func describe(_ s: Sample, target: Coordinate, language: Language = .english) -> Cue {
        let L = language
        guard let pos = s.position else { return .speak(SpeechText.noGPS(L)) }
        let dist = SpeechText.distance(Geo.distance(pos, target), L)
        guard let h = Self.heading(for: s) else {
            return .speak(L.t("Direction unreliable", "Usikker retning") + ", \(dist)")
        }
        let err = Geo.courseError(heading: h, bearing: Geo.bearing(from: pos, to: target))
        let deg = Int((abs(err) / 5).rounded() * 5)
        if deg == 0 || abs(err) <= 5 { return .speak(L.t("On course", "På kurs") + ", \(dist)") }
        if abs(err) > Self.turnAroundDegrees { return .speak(L.t("Turn around", "Snu") + ", \(dist)") }
        let turn = err < 0 ? L.t("Turn left", "Drei til venstre") : L.t("Turn right", "Drei til høyre")
        return .speak("\(turn), \(deg) \(L.t("degrees", "grader")), \(dist)")
    }

    // MARK: helpers

    public static func heading(for s: Sample, compass: Bool = true) -> Double? {
        if s.speed >= minCourseSpeed, let c = s.course, c >= 0 { return c }
        if compass, let h = s.compassHeading, let acc = s.compassAccuracy, acc >= 0, acc <= maxCompassError {
            return h
        }
        return nil
    }

    static func due(_ last: Date?, _ now: Date, _ gap: Double) -> Bool {
        last.map { now.timeIntervalSince($0) >= gap } ?? true
    }
}
