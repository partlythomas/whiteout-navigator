import Foundation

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
