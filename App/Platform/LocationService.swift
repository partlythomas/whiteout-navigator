import CoreLocation
import Combine
import WhiteoutCore

/// Wraps CLLocationManager and produces engine `Sample`s (design section 8).
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var status: CLAuthorizationStatus
    /// Last known position, also updated while browsing the map (when permission already exists).
    @Published private(set) var lastPosition: Coordinate?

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

    /// Asks When In Use, then Always (R10.2). Returns false when denied (R10.3).
    func ensureAuthorized() async -> Bool {
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
            for _ in 0..<600 where status == .notDetermined { try? await Task.sleep(nanoseconds: 100_000_000) }
        }
        if status == .authorizedWhenInUse { manager.requestAlwaysAuthorization() }
        return isAuthorized
    }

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
            self.watchdog = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    guard let self else { return }
                    if Date().timeIntervalSince(self.lastUpdate) > 2 {
                        self.continuation?.yield(Sample(time: Date(), position: nil))
                    }
                }
            }
        }
    }

    func stop() {
        guiding = false
        watchdog?.cancel(); watchdog = nil
        continuation?.finish(); continuation = nil
        manager.stopUpdatingHeading()
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        manager.showsBackgroundLocationIndicator = false
    }

    private func emit() {
        guard guiding, let loc = lastLocation, loc.horizontalAccuracy >= 0 else { return }
        let h = lastHeading
        let compass: Double? = (h?.trueHeading ?? -1) >= 0 ? h?.trueHeading : nil
        continuation?.yield(Sample(
            time: Date(),
            position: Coordinate(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude),
            horizontalAccuracy: loc.horizontalAccuracy,
            speed: loc.speed,
            course: loc.course >= 0 ? loc.course : nil,
            compassHeading: compass,
            compassAccuracy: h?.headingAccuracy))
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
        DispatchQueue.main.async { self.lastPosition = c }
        emit()
    }

    func locationManager(_ m: CLLocationManager, didUpdateHeading h: CLHeading) {
        lastHeading = h
        emit()
    }

    /// A calibration pop-up cannot be handled in a whiteout; the unreliable cue is used instead.
    func locationManagerShouldDisplayHeadingCalibration(_ m: CLLocationManager) -> Bool { false }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}
}
