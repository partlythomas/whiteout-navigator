import SwiftUI

/// Shown on first launch until accepted (R7.5).
struct SafetyNoticeView: View {
    @EnvironmentObject var env: AppEnvironment

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 56)).foregroundStyle(.orange)
            Text("Navigation aid only").font(.title).bold()
            Text("Whiteout Navigator helps you hold a course. It is not a replacement for a map, a compass, training or avalanche safety equipment. GPS can fail or be wrong, and batteries die in the cold.")
                .multilineTextAlignment(.center)
            Button { env.flags.safetyNoticeAccepted = true } label: {
                Text("I understand").bold().frame(maxWidth: .infinity, minHeight: 60)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .interactiveDismissDisabled()
    }
}
