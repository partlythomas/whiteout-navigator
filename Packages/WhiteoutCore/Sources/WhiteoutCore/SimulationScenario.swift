import Foundation

/// A scripted ski trip for the debug "Simulate navigation" button.
/// One sample per simulated second, through the situations a skier meets in a whiteout.
public enum SimulationScenario {
    public enum Phase: Int, CaseIterable, Sendable {
        case onCourse, driftRight, correct1, overshootLeft, correct2,
             breakTurning, compassDisturbed, wrongWay, hardTurn,
             gpsLost, poorAccuracy, finalApproach

        public func label(_ L: Language) -> String {
            switch self {
            case .onCourse: return L.t("On course", "På kurs")
            case .driftRight: return L.t("Drifting right", "Driver mot høyre")
            case .correct1, .correct2: return L.t("Correcting", "Korrigerer")
            case .overshootLeft: return L.t("Overshot to the left", "For langt mot venstre")
            case .breakTurning: return L.t("Break: standing, turning to find the course",
                                           "Pause: står og snur seg for å finne kursen")
            case .compassDisturbed: return L.t("Compass disturbed", "Kompasset forstyrres")
            case .wrongWay: return L.t("Heading the wrong way", "Går feil vei")
            case .hardTurn: return L.t("Hard turn", "Kraftig sving")
            case .gpsLost: return L.t("GPS signal lost", "Mistet GPS-signal")
            case .poorAccuracy: return L.t("Poor GPS accuracy", "Dårlig GPS-nøyaktighet")
            case .finalApproach: return L.t("Final approach", "Innspurt")
            }
        }
    }

    public struct Step: Sendable {
        public var sample: Sample
        public var phase: Phase
    }

    /// Start point used for a target: 900 m due south of it.
    public static func start(for target: Coordinate) -> Coordinate {
        Coordinate(lat: target.lat - 900 / 111_195, lon: target.lon)
    }

    /// Builds the trip toward `target`. Sample times start at `t0` and step by one second.
    public static func make(to target: Coordinate, from t0: Date = Date()) -> [Step] {
        var pos = start(for: target)
        var t = 0.0
        var out: [Step] = []
        let mPerDegLat = 111_195.0
        var mPerDegLon: Double { mPerDegLat * cos(pos.lat * .pi / 180) }

        func move(_ course: Double, _ speed: Double) {
            let r = course * .pi / 180
            pos = Coordinate(lat: pos.lat + speed * cos(r) / mPerDegLat,
                             lon: pos.lon + speed * sin(r) / mPerDegLon)
        }
        func bearing() -> Double { Geo.bearing(from: pos, to: target) }
        func add(_ phase: Phase, _ s: Sample) {
            out.append(Step(sample: s, phase: phase)); t += 1
        }
        /// Skiing at `speed` with the course `offset` degrees from the target bearing (+ = right).
        func ski(_ phase: Phase, seconds: Int, offset: Double, speed: Double = 3,
                 accuracy: Double = 5, fix: Bool = true) {
            for _ in 0..<seconds {
                let c = Geo.normalize360(bearing() + offset)
                move(c, speed)
                add(phase, Sample(time: t0.addingTimeInterval(t), position: fix ? pos : nil,
                                  horizontalAccuracy: accuracy, speed: speed, course: c))
            }
        }

        ski(.onCourse, seconds: 15, offset: 0)
        ski(.driftRight, seconds: 20, offset: 22)        // target on the left: small left cues
        ski(.correct1, seconds: 15, offset: 0)           // back on course
        ski(.overshootLeft, seconds: 18, offset: -45)    // target on the right: medium right cues
        ski(.correct2, seconds: 15, offset: 0)

        // Break: standing still with GPS jitter, facing 100 deg right of the target,
        // then turning slowly toward it until on course (compass in use).
        let spot = pos
        let jitter: [(Double, Double)] = [(0, 0), (4, -3), (-5, 2), (6, 4), (-3, -6), (5, 1), (-6, -2), (2, 5)]
        for i in 0..<45 {
            let (dn, de) = jitter[i % jitter.count]
            let p = Coordinate(lat: spot.lat + dn / mPerDegLat, lon: spot.lon + de / mPerDegLon)
            let facing: Double = i < 10 ? 100 : (i < 30 ? 100 - Double(i - 10) * 5 : 0)
            add(.breakTurning, Sample(time: t0.addingTimeInterval(t), position: p, horizontalAccuracy: 8,
                                      speed: i % 4 == 0 ? 0.8 : 0.2, course: nil,
                                      compassHeading: Geo.normalize360(bearing() + facing),
                                      compassAccuracy: 10))
        }
        // Still standing, but a magnet in the jacket makes the compass useless.
        for _ in 0..<12 {
            add(.compassDisturbed, Sample(time: t0.addingTimeInterval(t), position: spot, horizontalAccuracy: 8,
                                          speed: 0, compassHeading: 200, compassAccuracy: 45))
        }
        ski(.wrongWay, seconds: 10, offset: 165)          // sets off in the wrong direction: turn around
        ski(.hardTurn, seconds: 8, offset: -70)           // swings round too far: large right cues
        ski(.gpsLost, seconds: 20, offset: 0, fix: false) // under a cliff: signal lost, then back
        ski(.poorAccuracy, seconds: 20, offset: 0, accuracy: 70)
        // Final approach, faster, until inside the arrival radius.
        while Geo.distance(pos, target) > 15, out.count < 2000 {
            ski(.finalApproach, seconds: 1, offset: 0, speed: 4)
        }
        return out
    }
}
