import SwiftUI
import WhiteoutCore

struct SettingsScreen: View {
    @EnvironmentObject var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    private var announce: Binding<Int> {
        Binding(get: { env.settings.distanceAnnounceMetres ?? 0 },
                set: { env.settings.distanceAnnounceMetres = $0 == 0 ? nil : $0 })
    }

    var body: some View {
        Form {
            Section("Course") {
                Stepper(value: $env.settings.deadBandDegrees, in: 5...30, step: 1) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Dead band: ±\(Int(env.settings.deadBandDegrees))°")
                        Text("How far off course you can go before the app tells you to turn.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Stepper("Arrival radius: \(Int(env.settings.arrivalRadiusMetres)) m",
                        value: $env.settings.arrivalRadiusMetres, in: 10...100, step: 5)
                Picker("Say distance every", selection: announce) {
                    Text("Off").tag(0); Text("100 m").tag(100); Text("200 m").tag(200); Text("500 m").tag(500)
                }
            }
            Section {
                Toggle("Signal when standing still", isOn: $env.settings.stillSignalEnabled)
                if env.settings.stillSignalEnabled {
                    Picker("Every", selection: $env.settings.stillSignalSeconds) {
                        ForEach(GuidanceSettings.stillIntervalChoices, id: \.self) { Text("\($0) s").tag($0) }
                    }
                }
            } header: {
                Text("Standing still")
            } footer: {
                Text("Plays two soft low notes while you stand still, so you know guidance is still running.")
            }
            Section("Sound") {
                Picker("Cue style", selection: $env.settings.cueStyle) {
                    Text("Tones").tag(CueStyle.tones); Text("Speech").tag(CueStyle.speech)
                }
                VStack(alignment: .leading) {
                    Text("Volume")
                    Slider(value: $env.settings.cueVolume, in: 0...1)
                }
                Picker("Speech language", selection: $env.settings.speechLanguage) {
                    Text("System").tag(String?.none)
                    Text("English").tag(String?.some("en-US"))
                }
                NavigationLink("Test sounds") { TestSoundsScreen() }
            }
            Section {
                NavigationLink("About and map credits") { AboutView() }
                #if DEBUG
                Button("Simulate guidance (needs a target)") { env.startSimulation(); dismiss() }
                    .disabled(env.target == nil)
                #endif
            }
        }
        .navigationTitle("Settings")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
    }
}

struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Whiteout Navigator").font(.title2).bold()
                Text("A navigation aid. It does not replace a map, compass, training or avalanche safety equipment.")
                Text("Map data © OpenStreetMap contributors, SRTM. Map style © OpenTopoMap (CC-BY-SA).")
                Text("Location data stays on your phone. The only network use is downloading map tiles.")
            }.padding()
        }
        .navigationTitle("About")
    }
}
