import CoreLocation
import Combine
import os
import WhiteoutCore

/// Wraps CLLocationManager and produces engine `Sample`s (design section 8).
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate, LocationSource {
    @Published private(set) var status: CLAuthorizationStatus
    /// Last known position, also updated while browsing the map (when permission already exists).
    @Published private(set) var lastPosition: Coordinate?
    /// Direction I face on the map, in degrees from true north: GPS course while moving, else the compass.
    @Published private(set) var mapHeading: Double?

    /// Above this speed (m/s) the GPS course is trusted over the compass.
    private static let courseSpeed = 0.5
    private let manager = CLLocationManager()
    private var continuation: AsyncStream<Sample>.Continuation?
    private var lastLocation: CLLocation?
    private var lastHeading: CLHeading?
    private var lastUpdate = Date.distantPast
    private var watchdog: Task<Void, Never>?
    private var guiding = false

    override init() {
        status = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .otherNavigation
        manager.headingFilter = 5
        manager.headingOrientation = .portrait
    }

    var isAuthorized: Bool { status == .authorizedWhenInUse || status == .authorizedAlways }

    /// Passive position for the map screen. Never asks for permission (R10.2).
    func startPassiveIfAllowed() {
        guard isAuthorized, !guiding else { return }
        manager.startUpdatingLocation()
        manager.startUpdatingHeading()
    }

    /// Locate button: asks When In Use only if never asked (R10.2). Returns false when denied.
    func requestForLocate() -> Bool {
        switch status {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()   // passive updates start on the auth callback
            return true
        case .authorizedWhenInUse, .authorizedAlways:
            startPassiveIfAllowed()
            return true
        default:
            return false
        }
    }

    /// Asks When In Use, then Always (R10.2). Denied → `.denied` (R10.3). With "Precise Location"
    /// off it asks iOS for temporary full accuracy; still reduced → `.reducedAccuracy` (R10.4).
    func ensureAuthorized() async -> LocationAuthResult {
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
            for _ in 0..<600 where status == .notDetermined { try? await Task.sleep(nanoseconds: 100_000_000) }
        }
        guard isAuthorized else { return .denied }
        if status == .authorizedWhenInUse { manager.requestAlwaysAuthorization() }
        if manager.accuracyAuthorization == .reducedAccuracy {
            try? await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: Self.accuracyPurposeKey)
            if manager.accuracyAuthorization == .reducedAccuracy { return .reducedAccuracy }
        }
        return .ok
    }

    /// Key in Info.plist's NSLocationTemporaryUsageDescriptionDictionary.
    static let accuracyPurposeKey = "Navigation"

    func start() -> AsyncStream<Sample> {
        stop()
        guiding = true
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        manager.startUpdatingHeading()
        lastUpdate = Date()
        return AsyncStream { cont in
            self.continuation = cont
            // Watchdog: report "no fix" so signal loss is noticed even without callbacks (R7.1).
            // Runs on the main actor, like the delegate callbacks, so the state is never shared
            // across threads.
            self.watchdog = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    guard let self else { return }
                    if Date().timeIntervalSince(self.lastUpdate) > SampleCombiner.maxFixAge { self.emit() }
                }
            }
        }
    }

    func stop() {
        let wasGuiding = guiding
        guiding = false
        watchdog?.cancel(); watchdog = nil
        continuation?.finish(); continuation = nil
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        manager.showsBackgroundLocationIndicator = false
        // Keep the map's own position fresh after a trip.
        if wasGuiding { startPassiveIfAllowed() }
    }

    /// Sends the latest state. A fix older than 2 s goes out as "no fix", so compass updates
    /// never re-send an old position as if it were current (R7.1).
    private func emit() {
        guard guiding else { return }
        let h = lastHeading
        let compass: Double? = (h?.trueHeading ?? -1) >= 0 ? h?.trueHeading : nil
        let fix = lastLocation.map {
            LocationFix(coordinate: Coordinate(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude),
                        horizontalAccuracy: $0.horizontalAccuracy, speed: $0.speed,
                        course: $0.course >= 0 ? $0.course : nil, timestamp: $0.timestamp)
        }
        continuation?.yield(SampleCombiner.sample(fix: fix, compassHeading: compass,
                                                  compassAccuracy: h?.headingAccuracy, now: Date()))
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        DispatchQueue.main.async {
            self.status = m.authorizationStatus
            self.startPassiveIfAllowed()
        }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let l = locs.last else { return }
        lastLocation = l
        lastUpdate = Date()
        let c = Coordinate(lat: l.coordinate.latitude, lon: l.coordinate.longitude)
        let moving = l.speed >= Self.courseSpeed && l.course >= 0
        DispatchQueue.main.async {
            self.lastPosition = c
            if moving { self.mapHeading = l.course }
        }
        emit()
    }

    func locationManager(_ m: CLLocationManager, didUpdateHeading h: CLHeading) {
        lastHeading = h
        let speed = lastLocation?.speed ?? -1
        if speed < Self.courseSpeed, h.headingAccuracy >= 0 {
            let deg = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading
            DispatchQueue.main.async { self.mapHeading = deg }
        }
        emit()
    }

    /// A calibration pop-up cannot be handled in a whiteout; the unreliable cue is used instead.
    func locationManagerShouldDisplayHeadingCalibration(_ m: CLLocationManager) -> Bool { false }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Self.log.error("location error: \(String(describing: error), privacy: .public)")
    }

    private static let log = Logger(subsystem: "WhiteoutNavigator", category: "location")
}
