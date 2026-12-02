import Foundation

/// Spoken battery warnings at 20% and 10%, once each (R7.4).
public struct BatteryWarner {
    private var warned20 = false
    private var warned10 = false
    public init() {}

    /// `level` is 0...1; negative means unknown.
    public mutating func update(level: Double) -> Cue? {
        guard level >= 0 else { return nil }
        let pct = Int((level * 100).rounded())
        if pct <= 10, !warned10 { warned10 = true; warned20 = true; return .speak("Battery \(pct) percent") }
        if pct <= 20, pct > 10, !warned20 { warned20 = true; return .speak("Battery \(pct) percent") }
        return nil
    }
}

/// Headset button: first press = say direction, second press within 1 s = stop (R3.5, R5.3).
public struct HeadsetPressDetector {
    public enum Action: Equatable { case sayDirection, stop }
    public static let window = 1.0
    private var last: Date?
    public init() {}

    public mutating func press(at now: Date) -> Action {
        defer { last = now }
        if let l = last, now.timeIntervalSince(l) <= Self.window { last = nil; return .stop }
        return .sayDirection
    }
}
