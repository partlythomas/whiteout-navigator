import SwiftUI
import WhiteoutCore

struct OfflineAreasScreen: View {
    @EnvironmentObject var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    let bounds: GeoBounds

    var body: some View {
        NavigationStack {
            List {
                Section {
                    let count = TileMath.count(in: bounds)
                    let detail = TileMath.detailCount(in: bounds)
                    let limit = TileMath.maxDetailTiles
                    let allowed = TileMath.isAllowed(bounds)
                    let size = mb(TileMath.estimatedBytes(tileCount: count))
                    Text(env.t("\(count) tiles, about \(size)", "\(count) fliser, omtrent \(size)"))
                    Text(env.t("Detailed tiles: \(detail) of \(limit)", "Detaljerte fliser: \(detail) av \(limit)"))
                        .foregroundStyle(allowed ? Color.secondary : Color.orange)
                    if !allowed {
                        Text(env.t("Too big. Zoom in on the map first.", "For stort. Zoom inn på kartet først."))
                            .foregroundStyle(.orange)
                    }
                    if let p = env.downloadProgress {
                        ProgressView(value: Double(p.done + p.failed), total: Double(max(1, p.total)))
                        Text(env.t("\(p.done) of \(p.total) tiles, \(mb(p.bytes))",
                                   "\(p.done) av \(p.total) fliser, \(mb(p.bytes))"))
                        Button(env.t("Cancel", "Avbryt"), role: .destructive) { env.cancelDownload() }
                    } else {
                        Button(env.t("Download this view", "Last ned dette utsnittet")) {
                            env.download(bounds: bounds)
                        }
                        .disabled(!allowed)
                    }
                    if let e = env.downloadError { Text(e).foregroundStyle(.red) }
                } header: {
                    Text(env.t("Download this view", "Last ned dette utsnittet"))
                } footer: {
                    Text(env.t("OpenTopoMap is a free community service. It allows saving at most \(TileMath.maxDetailTiles) detailed tiles (zoom 13 and closer) per area, which covers about 6 × 6 km. Places you have looked at online are also kept for offline use, but iOS may clear them when space is low.",
                               "OpenTopoMap er en gratis dugnadstjeneste. Den tillater å lagre høyst \(TileMath.maxDetailTiles) detaljerte fliser (zoom 13 og nærmere) per område, som dekker omtrent 6 × 6 km. Steder du har sett på med nett blir også lagret for bruk uten nett, men iOS kan slette dem når det er lite plass."))
                }
                Section(env.t("Downloaded areas", "Nedlastede områder")) {
                    let areas = env.areas
                    if areas.isEmpty { Text(env.t("None yet", "Ingen ennå")).foregroundStyle(.secondary) }
                    ForEach(areas) { a in
                        VStack(alignment: .leading) {
                            Text(a.name)
                            Text("\(mb(a.bytes)) · " + (a.complete ? env.t("complete", "komplett")
                                                                   : env.t("incomplete", "ufullstendig")))
                                .font(.caption).foregroundStyle(a.complete ? Color.secondary : Color.orange)
                            if !a.complete && env.downloadProgress == nil {
                                Button(env.t("Retry", "Prøv igjen")) { env.retry(a) }
                                    .buttonStyle(.bordered).frame(minHeight: 44)
                            }
                        }
                        .swipeActions {
                            if a.id != env.downloadingAreaID {
                                Button(env.t("Delete", "Slett"), role: .destructive) { env.delete(a) }
                            }
                        }
                    }
                }
                Section {
                    Text(env.t("Maps: OpenTopoMap tiles, zoom 10 to 15.", "Kart: OpenTopoMap-fliser, zoom 10 til 15."))
                        .font(.footnote)
                }
            }
            .id(env.areasVersion)
            .navigationTitle(env.t("Offline maps", "Offline-kart"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button(env.t("Done", "Ferdig")) { dismiss() } }
            }
        }
    }

    private func mb(_ bytes: Int) -> String {
        let f = NumberFormatter()
        f.locale = env.lang.locale
        f.minimumFractionDigits = 1; f.maximumFractionDigits = 1
        return (f.string(from: NSNumber(value: Double(bytes) / 1_000_000)) ?? "0") + " MB"
    }
}
