import SwiftUI

/// Shown on first launch until accepted (R7.5).
struct SafetyNoticeView: View {
    @EnvironmentObject var env: AppEnvironment

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 56)).foregroundStyle(.orange)
            Text(env.t("Navigation aid only", "Kun et navigasjonshjelpemiddel")).font(.title).bold()
                .multilineTextAlignment(.center)
            Text(env.t("Whiteout Navigator helps you hold a course. It is not a replacement for a map, a compass, training or avalanche safety equipment. GPS can fail or be wrong, and batteries die in the cold.",
                       "Whiteout Navigator hjelper deg å holde kursen. Den erstatter ikke kart, kompass, opplæring eller skredutstyr. GPS kan svikte eller ta feil, og batterier tømmes fort i kulda."))
                .multilineTextAlignment(.center)
            Text(env.t("It follows a straight-line compass course to the target and knows nothing about the terrain in between: no warning for cliffs, sudden drops, cornices or avalanche terrain. Plan a safe line on the map first.",
                       "Den følger en rett kompasskurs mot målet og vet ingenting om terrenget imellom: ingen varsel om stup, brå fall, skavler eller skredterreng. Planlegg en trygg linje på kartet først."))
                .font(.callout).bold()
                .multilineTextAlignment(.center)
            Button { env.flags.safetyNoticeAccepted = true } label: {
                Text(env.t("I understand", "Jeg forstår")).bold().frame(maxWidth: .infinity, minHeight: 60)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .interactiveDismissDisabled()
    }
}
