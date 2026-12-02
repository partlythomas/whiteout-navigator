import Foundation

/// Words used when the cue style is speech (R8.3).
public enum SpeechText {
    /// Spoken turn cues are at least this far apart, so the phrases do not run together.
    public static let minTurnGapSeconds = 3.0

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
}
