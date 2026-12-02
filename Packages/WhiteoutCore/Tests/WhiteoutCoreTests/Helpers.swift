import Foundation
@testable import WhiteoutCore

let start = Coordinate(lat: 60, lon: 8)
/// About 1 km due north of `start`.
let target = Coordinate(lat: 60.009, lon: 8)
let t0 = Date(timeIntervalSince1970: 1_000_000)

func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

/// Sample where the course error is exactly `err` (target bearing is ~0 deg from `start`).
func moving(_ t: Double, err: Double, pos: Coordinate = start, acc: Double = 5) -> Sample {
    Sample(time: at(t), position: pos, horizontalAccuracy: acc, speed: 2,
           course: Geo.normalize360(-err))
}
func noFix(_ t: Double) -> Sample { Sample(time: at(t), position: nil) }

func isDistance(_ c: Cue) -> Bool { if case .distanceCall = c { return true } else { return false } }
func isTurn(_ c: Cue) -> Bool { if case .turn = c { return true } else { return false } }
