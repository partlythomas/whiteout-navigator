import SwiftUI
import WhiteoutCore

/// Plays every cue on demand (R8.4).
struct TestSoundsScreen: View {
    @EnvironmentObject var env: AppEnvironment

    private let items: [(String, Cue)] = [
        ("Turn left, small", .turn(.left, .small)), ("Turn left, medium", .turn(.left, .medium)),
        ("Turn left, large", .turn(.left, .large)), ("Turn right, small", .turn(.right, .small)),
        ("Turn right, medium", .turn(.right, .medium)), ("Turn right, large", .turn(.right, .large)),
        ("Turn around", .turnAround), ("On course tick", .onCourseTick), ("Back on course", .backOnCourse),
        ("Standing still", .standingStill),
        ("Arrived", .arrived), ("Signal lost", .signalLost), ("Signal restored", .signalRestored),
        ("Low accuracy", .lowAccuracy), ("Direction unreliable", .directionUnreliable),
        ("Guidance started", .guidanceStarted), ("Guidance stopped", .guidanceStopped),
        ("Speech example", .speak("Turn left, 20 degrees, 340 metres")),
    ]

    var body: some View {
        List(items, id: \.0) { item in
            Button(item.0) {
                env.controller.updateSettings(env.settings)
                env.controller.audio.activateSession()
                env.controller.play(item.1, error: Self.exampleError(item.1))
            }
            .frame(minHeight: 44)
        }
        .navigationTitle("Test sounds")
    }

    /// Example course errors so spoken turn cues include degrees.
    static func exampleError(_ cue: Cue) -> Double? {
        guard case .turn(let side, let u) = cue else { return nil }
        let deg: Double = u == .small ? 20 : (u == .medium ? 45 : 80)
        return side == .left ? -deg : deg
    }
}
