import Foundation

public enum CueStyle: String, Codable, Equatable, Sendable { case tones, speech }

public struct GuidanceSettings: Codable, Equatable, Sendable {
    public static let announceChoices = [100, 200, 500]

    public var deadBandDegrees: Double = 10        // 5...30
    public var arrivalRadiusMetres: Double = 25    // 10...100
    public var distanceAnnounceMetres: Int? = 200  // nil, 100, 200 or 500
    public var cueStyle: CueStyle = .tones
    public var cueVolume: Double = 0.8             // 0...1
    public var speechLanguage: String? = nil       // nil = system language

    public init() {}

    /// Returns a copy with every value forced into its allowed range.
    public func clamped() -> GuidanceSettings {
        var s = self
        s.deadBandDegrees = min(30, max(5, deadBandDegrees))
        s.arrivalRadiusMetres = min(100, max(10, arrivalRadiusMetres))
        s.cueVolume = min(1, max(0, cueVolume))
        if let d = distanceAnnounceMetres {
            s.distanceAnnounceMetres = Self.announceChoices.min { abs($0 - d) < abs($1 - d) }
        }
        return s
    }
}
