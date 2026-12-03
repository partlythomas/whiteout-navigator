import SwiftUI
import WhiteoutCore

/// High-contrast screen shown while guidance runs (R3.6, R9.3).
struct GuidanceScreen: View {
    @EnvironmentObject var env: AppEnvironment
    // Large by default for cold hands and a quick glance; all scale with Dynamic Type.
    @ScaledMetric(relativeTo: .largeTitle) private var arrowSize: CGFloat = 140
    @ScaledMetric(relativeTo: .title) private var statusSize: CGFloat = 34
    @ScaledMetric(relativeTo: .largeTitle) private var distanceSize: CGFloat = 44

    var body: some View {
        let d = env.controller.display
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 20) {
                if let phase = env.controller.simPhase, !LaunchOptions.hidesSimulationLabel {
                    Text(env.t("Simulation", "Simulering") + ": " + phase.label(env.lang))
                        .accessibilityIdentifier("simulationPhase")
                        .font(.headline).foregroundStyle(.black)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.yellow, in: Capsule())
                        .multilineTextAlignment(.center)
                }
                Spacer()
                Image(systemName: "location.north.fill")
                    .font(.system(size: arrowSize))
                    .foregroundStyle(.yellow)
                    .rotationEffect(.degrees(d.error ?? 0))
                    .opacity(d.error == nil ? 0.25 : 1)
                    .accessibilityLabel(errorText(d))
                Text(d.noFix ? SpeechText.noGPS(env.lang) : errorText(d))
                    .accessibilityIdentifier("guidanceStatus")
                    .font(.system(size: statusSize, weight: .bold)).foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                VStack(spacing: 6) {
                    Text(d.distance.map { env.lang.formatDistance($0, kmDecimals: 2) } ?? "-")
                        .font(.system(size: distanceSize, weight: .heavy)).minimumScaleFactor(0.5).lineLimit(1)
                    Text(infoText(d)).font(.title3)
                }
                .foregroundStyle(.white)
                Spacer()
                Button { env.controller.sayDirection() } label: {
                    Text(env.t("Say direction", "Si retning")).font(.title2).bold()
                        .frame(maxWidth: .infinity, minHeight: 70)
                }
                .buttonStyle(.borderedProminent).tint(.blue)
                .accessibilityIdentifier("sayDirectionButton")
                Button { env.controller.stop() } label: {
                    Text(env.t("Stop", "Stopp")).font(.largeTitle).bold()
                        .frame(maxWidth: .infinity, minHeight: 90)
                }
                .buttonStyle(.borderedProminent).tint(.red)
                .accessibilityIdentifier("stopButton")
            }
            .padding()
        }
        .preferredColorScheme(.dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func errorText(_ d: GuidanceController.Display) -> String {
        guard let e = d.error else { return env.t("Direction unknown", "Ukjent retning") }
        if abs(e) <= env.settings.deadBandDegrees { return env.t("On course", "På kurs") }
        let deg = Int(abs(e).rounded())
        return e < 0 ? env.t("Turn left \(deg)°", "Drei til venstre \(deg)°")
                     : env.t("Turn right \(deg)°", "Drei til høyre \(deg)°")
    }

    private func infoText(_ d: GuidanceController.Display) -> String {
        let word = env.t("Bearing", "Kurs")
        let b = d.bearing.map { String(format: "\(word) %03d°", Int($0.rounded()) % 360) } ?? "\(word) -"
        let a = d.accuracy.map { "GPS ±\(Int($0)) m" } ?? env.t("No GPS", "Ingen GPS")
        return "\(b)  ·  \(a)"
    }
}
