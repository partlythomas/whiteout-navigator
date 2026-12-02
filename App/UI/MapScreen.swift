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
                        Text("Download an area for contour maps")
                            .font(.footnote).padding(6)
                            .background(.thinMaterial, in: Capsule())
                    }
                    panel
                    Text("© OpenStreetMap contributors, SRTM | map style © OpenTopoMap (CC-BY-SA)")
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Whiteout Navigator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showAreas = true } label: { Label("Offline maps", systemImage: "square.and.arrow.down") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Label("Settings", systemImage: "gearshape") }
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
        .accessibilityLabel(tracking == .none ? "Go to my position" : "Change follow mode")
    }

    private var panel: some View {
        VStack(spacing: 10) {
            if let t = env.target {
                VStack(spacing: 2) {
                    Text(targetSummary(t)).font(.headline)
                    if !env.tileStore.isCovered(t) {
                        Text("No offline map at this target").font(.caption).foregroundStyle(.orange)
                    }
                }
                HStack {
                    Button(role: .destructive) { env.target = nil } label: {
                        Text("Clear Target").frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.bordered)
                    Button { env.startGuidance() } label: {
                        Text("Start Guidance").bold().frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.borderedProminent)
                }
            } else {
                Text("Long-press the map to set a target").font(.headline)
            }
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func targetSummary(_ t: Coordinate) -> String {
        guard let p = env.location.lastPosition else {
            return String(format: "Target %.4f, %.4f", t.lat, t.lon)
        }
        let d = Geo.distance(p, t)
        let dist = d >= 1000 ? String(format: "%.1f km", d / 1000) : "\(Int(d)) m"
        return String(format: "Target: %@, bearing %03d°", dist, Int(Geo.bearing(from: p, to: t).rounded()) % 360)
    }
}

struct PermissionDeniedView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "location.slash").font(.system(size: 48))
            Text("Location is off").font(.title2).bold()
            Text("Guidance cannot work without your position. Turn on Location for this app in Settings. Choose \"Always\" so guidance keeps working with the screen off.")
                .multilineTextAlignment(.center)
            Button("Open Settings") {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding()
    }
}
