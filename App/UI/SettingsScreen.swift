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
            Section {
                Picker(env.t("Language", "Språk"), selection: $env.settings.language) {
                    Text(env.t("System", "System")).tag(LanguageChoice.system)
                    Text("English").tag(LanguageChoice.english)
                    Text("Norsk").tag(LanguageChoice.norwegian)
                }
                .accessibilityIdentifier("languagePicker")
            } header: {
                Text(env.t("Language", "Språk"))
            } footer: {
                if env.norwegianVoiceMissing {
                    Text("Ingen norsk stemme er installert, så appen snakker engelsk. Installer en i Innstillinger → Tilgjengelighet → Opplest innhold → Stemmer.")
                        .foregroundStyle(.orange)
                }
            }
            Section(env.t("Course", "Kurs")) {
                Stepper(value: $env.settings.deadBandDegrees, in: 5...30, step: 1) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(env.t("Dead band", "Dødsone") + ": ±\(Int(env.settings.deadBandDegrees))°")
                        Text(env.t("How far off course you can go before the app tells you to turn.",
                                   "Hvor langt du kan komme ut av kurs før appen sier at du skal svinge."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Stepper(env.t("Arrival radius", "Ankomstradius") + ": \(Int(env.settings.arrivalRadiusMetres)) m",
                        value: $env.settings.arrivalRadiusMetres, in: 10...100, step: 5)
                Picker(env.t("Say distance every", "Si avstand hver"), selection: announce) {
                    Text(env.t("Off", "Av")).tag(0)
                    Text("100 m").tag(100); Text("200 m").tag(200); Text("500 m").tag(500)
                }
            }
            Section {
                Toggle(env.t("Heading line", "Retningslinje"), isOn: $env.settings.headingLineEnabled)
                    .accessibilityIdentifier("headingLineToggle")
                if env.settings.headingLineEnabled {
                    Picker(env.t("Length", "Lengde"), selection: $env.settings.headingLineMetres) {
                        ForEach(GuidanceSettings.headingLineChoices, id: \.self) { Text(env.lang.formatDistance(Double($0))).tag($0) }
                    }
                }
            } header: {
                Text(env.t("Map", "Kart"))
            } footer: {
                Text(env.t("Draws a line from your position in the direction you face, with distances and degrees. Use it to aim before you set a target.",
                           "Tegner en linje fra posisjonen din i retningen du peker, med avstander og grader. Bruk den til å sikte før du setter et mål."))
            }
            Section {
                Toggle(env.t("Signal when standing still", "Signal når du står stille"),
                       isOn: $env.settings.stillSignalEnabled)
                if env.settings.stillSignalEnabled {
                    Picker(env.t("Interval", "Intervall"), selection: $env.settings.stillSignalSeconds) {
                        ForEach(GuidanceSettings.stillIntervalChoices, id: \.self) { Text("\($0) s").tag($0) }
                    }
                }
            } header: {
                Text(env.t("Standing still", "Stå stille"))
            } footer: {
                Text(env.t("Plays two soft low notes while you stand still, so you know navigation is still running.",
                           "Spiller to dempede, dype toner mens du står stille, så du vet at navigasjonen fortsatt går."))
            }
            Section(env.t("Sound", "Lyd")) {
                Picker(env.t("Cue style", "Signaltype"), selection: $env.settings.cueStyle) {
                    Text(env.t("Tones", "Toner")).tag(CueStyle.tones)
                    Text(env.t("Speech", "Tale")).tag(CueStyle.speech)
                }
                VStack(alignment: .leading) {
                    Text(env.t("Volume", "Volum"))
                    Slider(value: $env.settings.cueVolume, in: 0...1)
                }
                NavigationLink(env.t("Test sounds", "Test lyder")) { TestSoundsScreen() }
            }
            Section {
                NavigationLink(env.t("About and map credits", "Om appen og kartkilder")) { AboutView() }
                #if DEBUG
                Button(env.t("Simulate navigation (needs a target)", "Simuler navigasjon (krever et mål)")) {
                    env.startSimulation(); dismiss()
                }
                .disabled(env.target == nil)
                .accessibilityIdentifier("simulateButton")
                #endif
            }
        }
        .navigationTitle(env.t("Settings", "Innstillinger"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button(env.t("Done", "Ferdig")) { dismiss() } }
        }
    }
}

struct AboutView: View {
    @EnvironmentObject var env: AppEnvironment

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Whiteout Navigator").font(.title2).bold()
                Text(env.t("A navigation aid. It does not replace a map, compass, training or avalanche safety equipment.",
                           "Et navigasjonshjelpemiddel. Det erstatter ikke kart, kompass, opplæring eller skredutstyr."))
                Text(env.t("It guides you along a straight-line compass course to the target and does not know the terrain in between: cliffs, sudden drops, cornices and avalanche terrain are not taken into account.",
                           "Appen leder deg langs en rett kompasskurs mot målet og kjenner ikke terrenget imellom: stup, brå fall, skavler og skredterreng tas ikke hensyn til."))
                    .bold()
                Text(env.t("Map data © OpenStreetMap contributors, SRTM. Map style © OpenTopoMap (CC-BY-SA).",
                           "Kartdata © OpenStreetMap-bidragsytere, SRTM. Kartstil © OpenTopoMap (CC-BY-SA)."))
                Text(env.t("Your position, target and settings stay on your phone. Map tiles are fetched from OpenTopoMap, so its server can see which map area you look at.",
                           "Posisjonen din, målet og innstillingene blir på telefonen. Kartfliser hentes fra OpenTopoMap, så tjeneren deres kan se hvilket kartområde du ser på."))
            }.padding()
        }
        .navigationTitle(env.t("About", "Om"))
    }
}
