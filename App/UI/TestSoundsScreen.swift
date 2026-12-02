import SwiftUI
import WhiteoutCore

/// Plays every tone and every spoken phrase on demand (R8.4).
struct TestSoundsScreen: View {
    @EnvironmentObject var env: AppEnvironment

    private let tones: [(String, Cue)] = [
        ("Turn left, small", .turn(.left, .small)), ("Turn left, medium", .turn(.left, .medium)),
        ("Turn left, large", .turn(.left, .large)), ("Turn right, small", .turn(.right, .small)),
        ("Turn right, medium", .turn(.right, .medium)), ("Turn right, large", .turn(.right, .large)),
        ("Turn around", .turnAround), ("On course tick", .onCourseTick), ("Back on course", .backOnCourse),
        ("Standing still", .standingStill),
        ("Arrived", .arrived), ("Signal lost", .signalLost), ("Signal restored", .signalRestored),
        ("Low accuracy", .lowAccuracy), ("Direction unreliable", .directionUnreliable),
        ("Guidance started", .guidanceStarted), ("Guidance stopped", .guidanceStopped),
    ]

    private let phrases = SpeechText.examples()

    var body: some View {
        List {
            Section {
                ForEach(tones, id: \.0) { item in
                    Button(item.0) { prepare(); env.controller.playTone(item.1) }
                        .frame(minHeight: 44)
                }
            } header: {
                Text("Tones")
            }
            Section {
                ForEach(phrases, id: \.label) { item in
                    Button {
                        prepare()
                        env.controller.speech.say(item.text, language: env.settings.speechLanguage)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.label)
                            Text("“\(item.text)”").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(minHeight: 44)
                }
            } header: {
                Text("Speech")
            } footer: {
                Text("Turn and status phrases replace tones when Cue style is Speech. Distance calls, \"Target reached\" and Say direction are always spoken.")
            }
        }
        .navigationTitle("Test sounds")
    }

    private func prepare() {
        env.controller.updateSettings(env.settings)
        env.controller.audio.activateSession()
    }
}
