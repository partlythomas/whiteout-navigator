import Foundation

public enum CueStyle: String, Codable, Equatable, Sendable { case tones, speech }

public struct GuidanceSettings: Codable, Equatable, Sendable {
    public static let announceChoices = [100, 200, 500]
    public static let stillIntervalChoices = [5, 10, 15, 30, 60]
    public static let headingLineChoices = [1000, 2000, 3000, 5000, 10000]

    public var deadBandDegrees: Double = 10        // 5...30
    public var arrivalRadiusMetres: Double = 25    // 10...100
    public var distanceAnnounceMetres: Int? = 200  // nil, 100, 200 or 500
    public var cueStyle: CueStyle = .tones
    public var cueVolume: Double = 0.8             // 0...1
    /// Language for screens and speech (R11). `.system` follows the phone.
    public var language: LanguageChoice = .system
    /// Periodic signal while standing still (R5.5). Off by default.
    public var stillSignalEnabled = false
    public var stillSignalSeconds = 15             // one of stillIntervalChoices
    /// Map: draw a line from my position along my heading, with distances and degrees. Off by default.
    public var headingLineEnabled = false
    public var headingLineMetres = 3000            // one of headingLineChoices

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
        let t = stillSignalSeconds
        s.stillSignalSeconds = Self.stillIntervalChoices.min { abs($0 - t) < abs($1 - t) }!
        let h = headingLineMetres
        s.headingLineMetres = Self.headingLineChoices.min { abs($0 - h) < abs($1 - h) }!
        return s
    }

    // Missing keys (settings saved by an older version) fall back to defaults.
    // `speechLanguage` is the old key (nil = system, "en-US" = English); it is read but not written.
    private enum CodingKeys: String, CodingKey {
        case deadBandDegrees, arrivalRadiusMetres, distanceAnnounceMetres, cueStyle, cueVolume,
             language, speechLanguage, stillSignalEnabled, stillSignalSeconds,
             headingLineEnabled, headingLineMetres
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GuidanceSettings()
        deadBandDegrees = try c.decodeIfPresent(Double.self, forKey: .deadBandDegrees) ?? d.deadBandDegrees
        arrivalRadiusMetres = try c.decodeIfPresent(Double.self, forKey: .arrivalRadiusMetres) ?? d.arrivalRadiusMetres
        distanceAnnounceMetres = c.contains(.distanceAnnounceMetres)
            ? try c.decodeIfPresent(Int.self, forKey: .distanceAnnounceMetres) : d.distanceAnnounceMetres
        cueStyle = try c.decodeIfPresent(CueStyle.self, forKey: .cueStyle) ?? d.cueStyle
        cueVolume = try c.decodeIfPresent(Double.self, forKey: .cueVolume) ?? d.cueVolume
        if let l = try c.decodeIfPresent(LanguageChoice.self, forKey: .language) {
            language = l
        } else {
            let old = try c.decodeIfPresent(String.self, forKey: .speechLanguage)
            language = old?.lowercased().hasPrefix("en") == true ? .english
                : old?.lowercased().hasPrefix("nb") == true ? .norwegian : .system
        }
        stillSignalEnabled = try c.decodeIfPresent(Bool.self, forKey: .stillSignalEnabled) ?? d.stillSignalEnabled
        stillSignalSeconds = try c.decodeIfPresent(Int.self, forKey: .stillSignalSeconds) ?? d.stillSignalSeconds
        headingLineEnabled = try c.decodeIfPresent(Bool.self, forKey: .headingLineEnabled) ?? d.headingLineEnabled
        headingLineMetres = try c.decodeIfPresent(Int.self, forKey: .headingLineMetres) ?? d.headingLineMetres
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(deadBandDegrees, forKey: .deadBandDegrees)
        try c.encode(arrivalRadiusMetres, forKey: .arrivalRadiusMetres)
        try c.encode(distanceAnnounceMetres, forKey: .distanceAnnounceMetres)
        try c.encode(cueStyle, forKey: .cueStyle)
        try c.encode(cueVolume, forKey: .cueVolume)
        try c.encode(language, forKey: .language)
        try c.encode(stillSignalEnabled, forKey: .stillSignalEnabled)
        try c.encode(stillSignalSeconds, forKey: .stillSignalSeconds)
        try c.encode(headingLineEnabled, forKey: .headingLineEnabled)
        try c.encode(headingLineMetres, forKey: .headingLineMetres)
    }
}
