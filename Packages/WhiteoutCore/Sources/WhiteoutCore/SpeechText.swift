import Foundation

/// Every phrase the app can speak, in one place (R8.3, R8.4).
public enum SpeechText {
    /// Spoken turn cues are at least this far apart, so the phrases do not run together.
    public static let minTurnGapSeconds = 3.0

    public static let targetReached = "Target reached"
    public static let noPosition = "No position yet"
    public static let noGPS = "No GPS signal"

    /// Distance rounded to 10 m, e.g. "340 metres".
    public static func distance(_ metres: Double) -> String {
        "\(Int((metres / 10).rounded() * 10)) metres"
    }

    /// Text for a cue in speech mode, or nil to keep the tone.
    /// `error` is the current signed course error in degrees, used for turn cues.
    public static func text(for cue: Cue, error: Double?) -> String? {
        switch cue {
        case .turn(let side, _):
            let deg = Int(((error.map(abs) ?? 0) / 5).rounded() * 5)
            let word = side == .left ? "Left" : "Right"
            return deg > 0 ? "\(word) \(deg)" : word
        case .turnAround: return "Turn around"
        case .backOnCourse: return "On course"
        case .standingStill: return "Standing still"
        case .directionUnreliable: return "Direction unreliable"
        case .signalLost: return "GPS signal lost"
        case .signalRestored: return "GPS signal back"
        case .lowAccuracy: return "Low GPS accuracy"
        case .guidanceStarted: return "Guidance started"
        case .guidanceStopped: return "Guidance stopped"
        case .arrived: return nil            // the arrival tone is followed by "Target reached"
        case .onCourseTick: return nil       // a spoken word every 10 s would be too much
        case .speak(let s): return s
        }
    }

    /// One example of every spoken phrase, for the Test sounds screen.
    /// "Say direction" texts come from the real engine, so they always match what guidance says.
    public static func examples() -> [(label: String, text: String)] {
        var out: [(String, String)] = []
        let turns: [(String, Cue, Double)] = [
            ("Left, small", .turn(.left, .small), -20), ("Left, medium", .turn(.left, .medium), -45),
            ("Left, large", .turn(.left, .large), -80), ("Right, small", .turn(.right, .small), 20),
            ("Right, medium", .turn(.right, .medium), 45), ("Right, large", .turn(.right, .large), 80),
        ]
        for (label, cue, err) in turns { out.append((label, text(for: cue, error: err)!)) }
        let others: [(String, Cue)] = [
            ("Turn around", .turnAround), ("Back on course", .backOnCourse), ("Standing still", .standingStill),
            ("Direction unreliable", .directionUnreliable), ("Signal lost", .signalLost),
            ("Signal restored", .signalRestored), ("Low accuracy", .lowAccuracy),
            ("Guidance started", .guidanceStarted), ("Guidance stopped", .guidanceStopped),
        ]
        for (label, cue) in others { out.append((label, text(for: cue, error: nil)!)) }
        out.append(("Distance call", distance(800)))
        out.append(("Arrived", targetReached))

        // "Say direction" answers, made by the engine for a target 340 m due north.
        let here = Coordinate(lat: 61.5, lon: 8.5)
        let target = Coordinate(lat: here.lat + 340 / 111_195, lon: here.lon)
        let engine = GuidanceEngine()
        func say(_ s: Sample) -> String {
            if case .speak(let t) = engine.describe(s, target: target) { return t }
            return ""
        }
        func heading(_ err: Double) -> Sample {
            Sample(time: Date(), position: here, speed: 2, course: Geo.normalize360(-err))
        }
        out.append(("Say direction: left", say(heading(-20))))
        out.append(("Say direction: right", say(heading(45))))
        out.append(("Say direction: on course", say(heading(0))))
        out.append(("Say direction: turn around", say(heading(170))))
        out.append(("Say direction: no compass", say(Sample(time: Date(), position: here, speed: 0))))
        out.append(("Say direction: no GPS", say(Sample(time: Date(), position: nil))))
        out.append(("Say direction: no position yet", noPosition))
        return out
    }
}
