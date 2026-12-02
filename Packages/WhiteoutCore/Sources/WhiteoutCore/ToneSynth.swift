import Foundation

/// One beep or sweep. Frequencies in Hz, duration and gap in milliseconds.
public struct ToneSegment: Equatable, Sendable {
    public var startHz: Double
    public var endHz: Double
    public var millis: Int
    public var gapAfterMillis: Int
    public var gain: Double
    public init(_ startHz: Double, _ endHz: Double? = nil, millis: Int, gap: Int = 0, gain: Double = 1) {
        self.startHz = startHz; self.endHz = endHz ?? startHz
        self.millis = millis; self.gapAfterMillis = gap; self.gain = gain
    }
}

public struct ToneSpec: Equatable, Sendable {
    public var pan: Float          // -1 left, 0 centre, +1 right
    public var segments: [ToneSegment]
}

/// Cue table from design section 7, plus mono-route glides (R4.9). No audio framework needed.
public enum ToneSynth {
    public static let sampleRate = 44_100.0

    private static func beeps(_ hz: Double, _ n: Int, _ ms: Int, _ gap: Int) -> [ToneSegment] {
        (0..<n).map { ToneSegment(hz, millis: ms, gap: $0 == n - 1 ? 0 : gap) }
    }

    /// `mono`: left falls, right rises, instead of relying on stereo position.
    public static func spec(for cue: Cue, mono: Bool = false) -> ToneSpec? {
        switch cue {
        case .turn(let side, let u):
            let (hz, n, ms, gap): (Double, Int, Int, Int)
            switch u {
            case .small: (hz, n, ms, gap) = (600, 1, 200, 0)
            case .medium: (hz, n, ms, gap) = (800, 2, 120, 80)
            case .large: (hz, n, ms, gap) = (1000, 3, 100, 60)
            }
            var segs: [ToneSegment]
            if mono {
                let end = side == .right ? hz * 1.4 : hz / 1.4
                segs = (0..<n).map { ToneSegment(hz, end, millis: ms, gap: $0 == n - 1 ? 0 : gap) }
                return ToneSpec(pan: 0, segments: segs)
            }
            segs = beeps(hz, n, ms, gap)
            if side == .right {                      // right differs in rhythm: trailing click
                segs[segs.count - 1].gapAfterMillis = 40
                segs.append(ToneSegment(hz, millis: 60, gain: 0.8))
            }
            return ToneSpec(pan: side == .left ? -1 : 1, segments: segs)
        case .turnAround:
            return ToneSpec(pan: 0, segments: [ToneSegment(400, 300, millis: 600, gap: 150),
                                               ToneSegment(400, 300, millis: 600)])
        case .onCourseTick: return ToneSpec(pan: 0, segments: [ToneSegment(500, millis: 40, gain: 0.3)])
        case .standingStill:     // two soft low notes, unlike any course cue
            return ToneSpec(pan: 0, segments: [ToneSegment(440, millis: 120, gap: 120, gain: 0.6),
                                               ToneSegment(330, millis: 180, gain: 0.6)])
        case .backOnCourse: return ToneSpec(pan: 0, segments: [ToneSegment(700, 1000, millis: 250)])
        case .arrived:
            return ToneSpec(pan: 0, segments: [ToneSegment(800, millis: 200, gap: 60),
                                               ToneSegment(1000, millis: 200, gap: 60),
                                               ToneSegment(1200, millis: 300)])
        case .signalLost: return ToneSpec(pan: 0, segments: beeps(300, 3, 300, 150))
        case .signalRestored: return ToneSpec(pan: 0, segments: beeps(1000, 2, 100, 80))
        case .lowAccuracy: return ToneSpec(pan: 0, segments: [ToneSegment(350, millis: 500)])
        case .directionUnreliable:
            return ToneSpec(pan: 0, segments: [ToneSegment(350, millis: 150, gap: 100),
                                               ToneSegment(450, millis: 150)])
        case .guidanceStarted: return ToneSpec(pan: 0, segments: [ToneSegment(500, 900, millis: 300)])
        case .guidanceStopped: return ToneSpec(pan: 0, segments: [ToneSegment(900, 500, millis: 300)])
        case .speak, .distanceCall, .targetReached, .nearTarget: return nil
        }
    }

    public static func totalMillis(_ s: ToneSpec) -> Int {
        s.segments.reduce(0) { $0 + $1.millis + $1.gapAfterMillis }
    }

    /// Mono PCM samples in -1...1 with 5 ms attack and release.
    public static func render(_ s: ToneSpec, sampleRate: Double = sampleRate) -> [Float] {
        var out: [Float] = []
        var phase = 0.0
        for seg in s.segments {
            let n = Int(sampleRate * Double(seg.millis) / 1000)
            let ramp = max(1, Int(sampleRate * 0.005))
            for i in 0..<n {
                let f = seg.startHz + (seg.endHz - seg.startHz) * Double(i) / Double(max(1, n - 1))
                phase += 2 * .pi * f / sampleRate
                var env = 1.0
                if i < ramp { env = Double(i) / Double(ramp) }
                if n - 1 - i < ramp { env = min(env, Double(n - 1 - i) / Double(ramp)) }
                out.append(Float(sin(phase) * env * seg.gain))
            }
            out.append(contentsOf: [Float](repeating: 0, count: Int(sampleRate * Double(seg.gapAfterMillis) / 1000)))
        }
        return out
    }
}
