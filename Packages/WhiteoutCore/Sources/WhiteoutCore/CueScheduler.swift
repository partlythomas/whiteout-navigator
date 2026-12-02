import Foundation

/// Decides which cue plays next (design section 7): safety > speech > turn > tick.
/// Stale turn and tick tones are dropped; safety cues and speech are never dropped.
public struct CueScheduler {
    public static let staleSeconds = 2.0

    public enum Priority: Int, Comparable {
        case tick = 0, turn = 1, speech = 2, safety = 3
        public static func < (a: Priority, b: Priority) -> Bool { a.rawValue < b.rawValue }
    }

    public static func priority(of cue: Cue) -> Priority {
        switch cue {
        case .signalLost, .signalRestored, .lowAccuracy, .arrived, .directionUnreliable,
             .guidanceStarted, .guidanceStopped: return .safety
        case .turn, .turnAround, .backOnCourse: return .turn
        case .onCourseTick, .standingStill: return .tick
        case .speak, .distanceCall, .targetReached, .nearTarget: return .speech
        }
    }

    private var pending: [(cue: Cue, time: Date)] = []

    public init() {}

    public mutating func submit(_ cue: Cue, at time: Date) { pending.append((cue, time)) }

    /// Next cue to play. Nothing is released while speech plays; meanwhile only stale
    /// turn/tick tones are dropped, never safety cues or speech.
    public mutating func next(at now: Date, speechPlaying: Bool) -> Cue? {
        pending.removeAll { c in
            let p = Self.priority(of: c.cue)
            return (p == .turn || p == .tick) && now.timeIntervalSince(c.time) > Self.staleSeconds
        }
        if speechPlaying { return nil }
        guard !pending.isEmpty else { return nil }
        // Highest priority first, oldest first within a priority.
        var best = 0
        for i in pending.indices {
            let a = Self.priority(of: pending[i].cue), b = Self.priority(of: pending[best].cue)
            if a > b { best = i }
        }
        return pending.remove(at: best).cue
    }

    public var isEmpty: Bool { pending.isEmpty }
}
