import SwiftUI
import MapKit
import WhiteoutCore

struct MapScreen: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var bounds = GeoBounds(south: 60, west: 7, north: 63, east: 10)
    @State private var showAreas = false
    @State private var showSettings = false
    @State private var tracking: MKUserTrackingMode = .none

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                MapView(store: env.tileStore,
                        hasAreas: !env.areas.isEmpty,
                        areasVersion: env.areasVersion,
                        target: env.target,
                        targetTitle: env.t("Target", "Mål"),
                        canShowUser: env.location.isAuthorized,
                        trackingMode: tracking,
                        onLongPress: { env.target = $0 },
                        onRegionChange: { bounds = $0 },
                        onTrackingChange: { tracking = $0 })
                    .ignoresSafeArea()
                VStack {
                    HStack {
                        Spacer()
                        locateButton
                    }
                    Spacer()
                }
                .padding(.top, 8).padding(.trailing, 12)
                VStack(spacing: 8) {
                    if env.areas.isEmpty {
                        Text(env.t("Download an area for contour maps", "Last ned et område for å få kart med høydekurver"))
                            .font(.footnote).padding(6)
                            .background(.thinMaterial, in: Capsule())
                    }
                    panel
                    Text(env.t("© OpenStreetMap contributors, SRTM | map style © OpenTopoMap (CC-BY-SA)",
                               "© OpenStreetMap-bidragsytere, SRTM | kartstil © OpenTopoMap (CC-BY-SA)"))
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Whiteout Navigator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showAreas = true } label: {
                        Label(env.t("Offline maps", "Offline-kart"), systemImage: "square.and.arrow.down")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Label(env.t("Settings", "Innstillinger"), systemImage: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showAreas) { OfflineAreasScreen(bounds: bounds) }
            .sheet(isPresented: $showSettings) { NavigationStack { SettingsScreen() } }
            .fullScreenCover(isPresented: .constant(env.controller.isActive)) {
                GuidanceScreen().environmentObject(env)
            }
            .fullScreenCover(isPresented: .constant(!env.flags.safetyNoticeAccepted)) {
                SafetyNoticeView().environmentObject(env)
            }
            .sheet(isPresented: $env.showPermissionDenied) { PermissionDeniedView() }
        }
    }

    /// Tap: follow my position. Tap again: also turn the map with my heading. Tap again: stop.
    private var locateButton: some View {
        Button {
            guard env.location.requestForLocate() else { env.showPermissionDenied = true; return }
            switch tracking {
            case .none: tracking = .follow
            case .follow: tracking = .followWithHeading
            default: tracking = .none
            }
        } label: {
            Image(systemName: tracking == .followWithHeading ? "location.north.line.fill"
                              : tracking == .follow ? "location.fill" : "location")
                .font(.title2)
                .frame(width: 60, height: 60)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        }
        .accessibilityLabel(tracking == .none ? env.t("Go to my position", "Gå til min posisjon")
                                              : env.t("Change follow mode", "Bytt følgemodus"))
    }

    private var panel: some View {
        VStack(spacing: 10) {
            if let t = env.target {
                VStack(spacing: 2) {
                    Text(targetSummary(t)).font(.headline)
                    if !env.tileStore.isCovered(t) {
                        Text(env.t("No offline map at this target", "Ingen offline-kart ved dette målet"))
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                HStack {
                    Button(role: .destructive) { env.target = nil } label: {
                        Text(env.t("Clear Target", "Fjern mål")).frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.bordered)
                    Button { env.startGuidance() } label: {
                        Text(env.t("Start Navigation", "Start navigasjon")).bold()
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.borderedProminent)
                }
            } else {
                Text(env.t("Long-press the map to set a target", "Trykk og hold på kartet for å sette et mål"))
                    .font(.headline)
            }
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func targetSummary(_ t: Coordinate) -> String {
        guard let p = env.location.lastPosition else {
            return env.t("Target", "Mål") + String(format: " %.4f, %.4f", t.lat, t.lon)
        }
        let dist = env.lang.formatDistance(Geo.distance(p, t))
        let bearing = String(format: "%03d°", Int(Geo.bearing(from: p, to: t).rounded()) % 360)
        return env.t("Target: \(dist), bearing \(bearing)", "Mål: \(dist), kurs \(bearing)")
    }
}

struct PermissionDeniedView: View {
    @EnvironmentObject var env: AppEnvironment

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "location.slash").font(.system(size: 48))
            Text(env.t("Location is off", "Posisjon er slått av")).font(.title2).bold()
            Text(env.t("Navigation cannot work without your position. Turn on Location for this app in Settings. Choose \"Always\" so navigation keeps working with the screen off.",
                       "Navigasjon virker ikke uten posisjonen din. Slå på Posisjon for denne appen i Innstillinger. Velg «Alltid» så navigasjonen fortsetter når skjermen er av."))
                .multilineTextAlignment(.center)
            Button(env.t("Open Settings", "Åpne Innstillinger")) {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding()
    }
}
