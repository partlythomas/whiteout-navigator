import SwiftUI
import WhiteoutCore

struct OfflineAreasScreen: View {
    @EnvironmentObject var env: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    let bounds: GeoBounds

    var body: some View {
        NavigationStack {
            List {
                Section("Download this view") {
                    let count = TileMath.count(in: bounds)
                    let allowed = TileMath.isAllowed(tileCount: count)
                    Text("\(count) tiles, about \(mb(TileMath.estimatedBytes(tileCount: count)))")
                    if !allowed {
                        Text("Too big. Zoom in on the map first (limit \(TileMath.maxTiles) tiles).")
                            .foregroundStyle(.orange)
                    }
                    if let p = env.downloadProgress {
                        ProgressView(value: Double(p.done + p.failed), total: Double(max(1, p.total)))
                        Text("\(p.done) of \(p.total) tiles, \(mb(p.bytes))")
                        Button("Cancel", role: .destructive) { env.cancelDownload() }
                    } else {
                        Button("Download this view") { env.download(bounds: bounds) }.disabled(!allowed)
                    }
                    if let e = env.downloadError { Text(e).foregroundStyle(.red) }
                }
                Section("Downloaded areas") {
                    let areas = env.areas
                    if areas.isEmpty { Text("None yet").foregroundStyle(.secondary) }
                    ForEach(areas) { a in
                        VStack(alignment: .leading) {
                            Text(a.name)
                            Text("\(mb(a.bytes)) · \(a.complete ? "complete" : "incomplete")")
                                .font(.caption).foregroundStyle(a.complete ? Color.secondary : Color.orange)
                        }
                        .swipeActions { Button("Delete", role: .destructive) { env.delete(a) } }
                    }
                }
                Section { Text("Maps: OpenTopoMap tiles, zoom 10 to 15.").font(.footnote) }
            }
            .id(env.areasVersion)
            .navigationTitle("Offline maps")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }

    private func mb(_ bytes: Int) -> String {
        String(format: "%.1f MB", Double(bytes) / 1_000_000)
    }
}
