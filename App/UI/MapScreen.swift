import SwiftUI
import MapKit
import WhiteoutCore

struct MapScreen: View {
    @EnvironmentObject var env: AppEnvironment
    @State private var showAreas = false
    @State private var showSettings = false
    @State private var tracking: MKUserTrackingMode = .none
    @State private var rotation: Double = 0
    @State private var northResets = 0
    @State private var headingEnd: (Coordinate, Double, Double)?

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                MapView(store: env.tileStore,
                        cache: env.tileCache,
                        areasVersion: env.areasVersion,
                        target: env.target,
                        targetTitle: env.t("Target", "Mål"),
                        canShowUser: env.location.isAuthorized,
                        trackingMode: tracking,
                        heading: env.location.mapHeading,
                        headingLine: env.settings.headingLineEnabled,
                        lang: env.lang,
                        onLongPress: { env.target = $0 },
                        onRegionChange: { env.mapRegion = $0 },
                        onTrackingChange: { tracking = $0 },
                        onRotationChange: { rotation = $0 },
                        onHeadingLineEnd: { headingEnd = $0 },
                        northResets: northResets,
                        initialRegion: env.initialMapRegion,
                        tileFetch: env.tileFetch)
                    .ignoresSafeArea()
                VStack {
                    HStack {
                        Spacer()
                        VStack(spacing: 10) {
                            locateButton
                            if isRotated { northButton }
                        }
                    }
                    Spacer()
                }
                .padding(.top, 8).padding(.trailing, 12)
                VStack(spacing: 8) {
                    panel
                }
                .padding(.horizontal).padding(.bottom, 36)   // keep clear of Apple's Maps / Legal mark
                // Map credit at the bottom of the screen, right of Apple's Legal mark.
                HStack {
                    Text(env.t("© OpenStreetMap contributors, SRTM | map style © OpenTopoMap (CC-BY-SA)",
                               "© OpenStreetMap-bidragsytere, SRTM | kartstil © OpenTopoMap (CC-BY-SA)"))
                        .font(.system(size: 9))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(Color.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 3))
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                .padding(.leading, 40).padding(.trailing, 8).padding(.bottom, 10)
            }
            .navigationTitle("Whiteout Navigator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showAreas = true } label: {
                        Label(env.t("Offline maps", "Offline-kart"), systemImage: "square.and.arrow.down")
                    }
                    .accessibilityIdentifier("offlineMapsButton")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Label(env.t("Settings", "Innstillinger"), systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("settingsButton")
                }
            }
            .sheet(isPresented: $showAreas) { OfflineAreasScreen(bounds: env.mapRegion.bounds) }
            .sheet(isPresented: $showSettings) { NavigationStack { SettingsScreen() } }
            .fullScreenCover(isPresented: .constant(env.controller.isActive)) {
                GuidanceScreen().environmentObject(env)
            }
            .fullScreenCover(isPresented: .constant(!env.flags.safetyNoticeAccepted)) {
                SafetyNoticeView().environmentObject(env)
            }
            .sheet(item: $env.permissionProblem) { problem in PermissionDeniedView(problem: problem) }
        }
    }

    /// More than half a degree off north (either way).
    private var isRotated: Bool {
        let r = rotation.truncatingRemainder(dividingBy: 360)
        return min(abs(r), 360 - abs(r)) > 0.5
    }

    /// Shown only while the map is turned; tap to turn it back to north up.
    private var northButton: some View {
        Button {
            if tracking == .followWithHeading { tracking = .follow }
            northResets += 1
        } label: {
            // Compass; the symbol's needle points up-right, so -45° makes it point north.
            Image(systemName: "safari")
                .font(.title2)
                .rotationEffect(.degrees(-rotation - 45))
                .frame(width: 60, height: 60)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        }
        .accessibilityIdentifier("northButton")
        .accessibilityLabel(env.t("Turn map to north", "Snu kartet mot nord"))
    }

    /// Tap: follow my position. Tap again: also turn the map with my heading. Tap again: stop.
    private var locateButton: some View {
        Button {
            guard env.location.requestForLocate() else { env.permissionProblem = .denied; return }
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
        .accessibilityIdentifier("locateButton")
        .accessibilityLabel(tracking == .none ? env.t("Go to my position", "Gå til min posisjon")
                                              : env.t("Change follow mode", "Bytt følgemodus"))
    }

    private var panel: some View {
        VStack(spacing: 10) {
            if let t = env.target {
                VStack(spacing: 2) {
                    Text(targetSummary(t)).font(.headline).accessibilityIdentifier("targetSummary")
                    if !env.isCovered(t) {
                        Text(env.t("No offline map at this target", "Ingen offline-kart ved dette målet"))
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                HStack {
                    Button(role: .destructive) { env.target = nil } label: {
                        Text(env.t("Clear Target", "Fjern mål")).frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.bordered).accessibilityIdentifier("clearTarget")
                    Button { env.startGuidance() } label: {
                        Text(env.t("Start Navigation", "Start navigasjon")).bold()
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }.buttonStyle(.borderedProminent).accessibilityIdentifier("startNavigation")
                }
            } else {
                Text(env.t("Long-press the map to set a target", "Trykk og hold på kartet for å sette et mål"))
                    .accessibilityIdentifier("targetHint")
                    .font(.headline)
                if let (end, metres, heading) = headingEnd {
                    // Quick target in the field: the end of the heading line (zoom to change the distance).
                    let deg = String(format: "%03d°", Int(heading.rounded()) % 360)
                    Text(env.t("Or set it at the end of the heading line", "Eller sett det ved enden av retningslinjen"))
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Text(env.t("Distance: \(env.lang.formatDistance(metres)) at \(deg)",
                               "Distanse: \(env.lang.formatDistance(metres)) på \(deg)"))
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button { env.target = end } label: {
                        Text(env.t("Set target", "Sett mål"))
                            .bold().frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("targetAtLineEnd")
                }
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
    let problem: LocationAuthResult

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: problem == .reducedAccuracy ? "location.circle" : "location.slash")
                .font(.system(size: 48))
            if problem == .reducedAccuracy {
                Text(env.t("Precise Location is off", "Nøyaktig posisjon er av")).font(.title2).bold()
                Text(env.t("With Precise Location off, your position can be kilometres wrong, so navigation cannot work. In Settings, open this app, tap Location and turn on Precise Location.",
                           "Uten nøyaktig posisjon kan posisjonen din være kilometer feil, så navigasjon virker ikke. I Innstillinger, åpne denne appen, trykk Posisjon og slå på Nøyaktig posisjon."))
                    .multilineTextAlignment(.center)
            } else {
                Text(env.t("Location is off", "Posisjon er slått av")).font(.title2).bold()
                Text(env.t("Navigation cannot work without your position. Turn on Location for this app in Settings. Choose \"Always\" so navigation keeps working with the screen off.",
                           "Navigasjon virker ikke uten posisjonen din. Slå på Posisjon for denne appen i Innstillinger. Velg «Alltid» så navigasjonen fortsetter når skjermen er av."))
                    .multilineTextAlignment(.center)
            }
            Button(env.t("Open Settings", "Åpne Innstillinger")) {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
            .buttonStyle(.borderedProminent).controlSize(.large)
        }
        .padding()
    }
}
