import SwiftUI
import WhiteoutCore

/// Plays every tone and every spoken phrase on demand (R8.4).
struct TestSoundsScreen: View {
    @EnvironmentObject var env: AppEnvironment

    private var tones: [(String, Cue)] {
        let t = env.t
        return [
            (t("Turn left, small", "Sving til venstre, liten"), .turn(.left, .small)),
            (t("Turn left, medium", "Sving til venstre, middels"), .turn(.left, .medium)),
            (t("Turn left, large", "Sving til venstre, stor"), .turn(.left, .large)),
            (t("Turn right, small", "Sving til høyre, liten"), .turn(.right, .small)),
            (t("Turn right, medium", "Sving til høyre, middels"), .turn(.right, .medium)),
            (t("Turn right, large", "Sving til høyre, stor"), .turn(.right, .large)),
            (t("Turn around", "Snu"), .turnAround),
            (t("On course tick", "På kurs-tikk"), .onCourseTick),
            (t("Back on course", "Tilbake på kurs"), .backOnCourse),
            (t("Standing still", "Står stille"), .standingStill),
            (t("Arrived", "Fremme"), .arrived),
            (t("Signal lost", "Mistet signal"), .signalLost),
            (t("Signal restored", "Signal tilbake"), .signalRestored),
            (t("Low accuracy", "Dårlig nøyaktighet"), .lowAccuracy),
            (t("Direction unreliable", "Usikker retning"), .directionUnreliable),
            (t("Navigation started", "Navigasjon startet"), .guidanceStarted),
            (t("Navigation stopped", "Navigasjon stoppet"), .guidanceStopped),
        ]
    }

    var body: some View {
        List {
            Section {
                ForEach(tones, id: \.0) { item in
                    Button(item.0) { prepare(); env.controller.playTone(item.1) }
                        .frame(minHeight: 44)
                }
            } header: {
                Text(env.t("Tones", "Toner"))
            }
            Section {
                ForEach(SpeechText.examples(env.controller.language), id: \.label) { item in
                    Button {
                        prepare()
                        env.controller.speech.say(item.text, language: env.controller.language)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.label)
                            Text(env.lang == .english ? "“\(item.text)”" : "«\(item.text)»")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(minHeight: 44)
                }
            } header: {
                Text(env.t("Speech", "Tale"))
            } footer: {
                Text(env.t("Turn and status phrases replace tones when Cue style is Speech. Distance calls, \"Target reached\" and Say direction are always spoken.",
                           "Svinge- og statusfraser erstatter tonene når Signaltype er Tale. Avstand, «Målet er nådd» og Si retning blir alltid sagt."))
            }
        }
        .navigationTitle(env.t("Test sounds", "Test lyder"))
    }

    private func prepare() {
        env.controller.updateSettings(env.settings)
        env.controller.audio.activateSession()
    }
}
