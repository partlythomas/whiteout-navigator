import SwiftUI
import WhiteoutCore

struct OfflineAreasScreen: View {
    @EnvironmentObject var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    let bounds: GeoBounds

    var body: some View {
        NavigationStack {
            List {
                Section(env.t("Download this view", "Last ned dette utsnittet")) {
                    let count = TileMath.count(in: bounds)
                    let allowed = TileMath.isAllowed(tileCount: count)
                    let size = mb(TileMath.estimatedBytes(tileCount: count))
                    Text(env.t("\(count) tiles, about \(size)", "\(count) fliser, omtrent \(size)"))
                    if !allowed {
                        Text(env.t("Too big. Zoom in on the map first (limit \(TileMath.maxTiles) tiles).",
                                   "For stort. Zoom inn på kartet først (grense \(TileMath.maxTiles) fliser)."))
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
                        }
                        .swipeActions {
                            Button(env.t("Delete", "Slett"), role: .destructive) { env.delete(a) }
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
