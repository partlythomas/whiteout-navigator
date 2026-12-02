import SwiftUI
import WhiteoutCore

/// High-contrast screen shown while guidance runs (R3.6, R9.3).
struct GuidanceScreen: View {
    @EnvironmentObject var env: AppEnvironment

    var body: some View {
        let d = env.controller.display
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 20) {
                Spacer()
                Image(systemName: "location.north.fill")
                    .font(.system(size: 140))
                    .foregroundStyle(.yellow)
                    .rotationEffect(.degrees(d.error ?? 0))
                    .opacity(d.error == nil ? 0.25 : 1)
                    .accessibilityLabel(errorText(d))
                Text(d.status.isEmpty ? errorText(d) : d.status)
                    .font(.system(size: 34, weight: .bold)).foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                VStack(spacing: 6) {
                    Text(distText(d)).font(.system(size: 44, weight: .heavy))
                    Text(infoText(d)).font(.title3)
                }
                .foregroundStyle(.white)
                Spacer()
                Button { env.controller.sayDirection() } label: {
                    Text("Say direction").font(.title2).bold().frame(maxWidth: .infinity, minHeight: 70)
                }
                .buttonStyle(.borderedProminent).tint(.blue)
                Button { env.controller.stop() } label: {
                    Text("Stop").font(.largeTitle).bold().frame(maxWidth: .infinity, minHeight: 90)
                }
                .buttonStyle(.borderedProminent).tint(.red)
            }
            .padding()
        }
        .preferredColorScheme(.dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func errorText(_ d: GuidanceController.Display) -> String {
        guard let e = d.error else { return "Direction unknown" }
        if abs(e) <= env.settings.deadBandDegrees { return "On course" }
        return "Turn \(e < 0 ? "left" : "right") \(Int(abs(e).rounded()))°"
    }

    private func distText(_ d: GuidanceController.Display) -> String {
        guard let m = d.distance else { return "-" }
        return m >= 1000 ? String(format: "%.2f km", m / 1000) : "\(Int(m)) m"
    }

    private func infoText(_ d: GuidanceController.Display) -> String {
        let b = d.bearing.map { String(format: "Bearing %03d°", Int($0.rounded()) % 360) } ?? "Bearing -"
        let a = d.accuracy.map { "GPS ±\(Int($0)) m" } ?? "No GPS"
        let bat = d.battery >= 0 ? "Battery \(Int(d.battery * 100))%" : ""
        return [b, a, bat].filter { !$0.isEmpty }.joined(separator: "  ·  ")
    }
}
