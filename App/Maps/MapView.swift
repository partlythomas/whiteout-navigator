import SwiftUI
import MapKit
import WhiteoutCore

final class TargetAnnotation: NSObject, MKAnnotation {
    dynamic var coordinate: CLLocationCoordinate2D
    let title: String?
    init(_ c: Coordinate, title: String) {
        coordinate = CLLocationCoordinate2D(latitude: c.lat, longitude: c.lon)
        self.title = title
    }
}

final class HeadingLine: MKPolyline {}

final class HeadingLabelAnnotation: NSObject, MKAnnotation {
    dynamic var coordinate: CLLocationCoordinate2D
    let text: String
    init(_ c: Coordinate, text: String) {
        coordinate = CLLocationCoordinate2D(latitude: c.lat, longitude: c.lon)
        self.text = text
    }
}

/// My position on the map: the yellow navigation arrow, turned to my heading.
final class PositionArrowView: MKAnnotationView {
    static let id = "positionArrow"
    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        image = Self.arrowImage()
        canShowCallout = false
        isAccessibilityElement = true
        accessibilityLabel = "My position"
        zPriority = .max
    }
    required init?(coder: NSCoder) { fatalError() }

    /// The navigation-screen arrow (SF Symbol "location.north.fill"), baked into a bitmap in
    /// fixed yellow. Setting the symbol directly let the map view render it black on device.
    private static func arrowImage() -> UIImage {
        let cfg = UIImage.SymbolConfiguration(pointSize: 34, weight: .bold)
        guard let symbol = UIImage(systemName: "location.north.fill", withConfiguration: cfg) else {
            return UIImage()
        }
        let yellow = UIColor(red: 1.0, green: 0.84, blue: 0.0, alpha: 1)
        let img = UIGraphicsImageRenderer(size: symbol.size).image { ctx in
            symbol.draw(at: .zero)                         // shape as alpha mask
            yellow.setFill()
            ctx.fill(CGRect(origin: .zero, size: symbol.size), blendMode: .sourceIn)
        }
        return img.withRenderingMode(.alwaysOriginal)
    }

    /// `heading` and `mapHeading` in degrees from north; nil heading = unknown, shown faded.
    func point(heading: Double?, mapHeading: Double) {
        alpha = heading == nil ? 0.5 : 1
        transform = CGAffineTransform(rotationAngle: ((heading ?? 0) - mapHeading) * .pi / 180)
    }
}

/// MKMapView with the OpenTopoMap overlay, long-press to set the target, and a line to it.
struct MapView: UIViewRepresentable {
    let store: OfflineTileStore
    let cache: OfflineTileStore
    let areasVersion: Int
    let target: Coordinate?
    let targetTitle: String
    let canShowUser: Bool
    /// Follow mode set by the locate button; MapKit drops it to `.none` when the user pans.
    let trackingMode: MKUserTrackingMode
    /// My heading in degrees from north; nil = unknown.
    var heading: Double? = nil
    /// Draw the heading line. Its on-screen length is fixed; its distances follow the zoom.
    var headingLine = false
    var lang: Language = .english
    var onLongPress: (Coordinate) -> Void
    var onRegionChange: (MapRegion) -> Void
    var onTrackingChange: (MKUserTrackingMode) -> Void = { _ in }
    /// Map rotation in degrees (0 = north up), reported after each pan, zoom or turn.
    var onRotationChange: (Double) -> Void = { _ in }
    /// The heading line's end point, length in metres and heading in degrees; nil while no line is drawn.
    var onHeadingLineEnd: ((Coordinate, Double, Double)?) -> Void = { _ in }
    /// Bumped by the north button; each new value turns the map back to north up.
    var northResets = 0
    /// Where the map opens: the last viewed area (R1.1).
    var initialRegion: MapRegion = .firstLaunch
    /// Tile network fetch; nil = OpenTopoMap. UI tests pass an offline stub.
    var tileFetch: OfflineTileOverlay.Fetch? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView()
        m.delegate = context.coordinator
        m.isPitchEnabled = false   // no two-finger tilt; the map stays flat
        m.showsCompass = false     // our own north button replaces it
        m.accessibilityIdentifier = "map"
        m.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: initialRegion.centerLat, longitude: initialRegion.centerLon),
            span: MKCoordinateSpan(latitudeDelta: initialRegion.spanLat, longitudeDelta: initialRegion.spanLon))
        let lp = UILongPressGestureRecognizer(target: context.coordinator,
                                              action: #selector(Coordinator.longPress(_:)))
        lp.minimumPressDuration = 0.5
        m.addGestureRecognizer(lp)
        return m
    }

    func updateUIView(_ m: MKMapView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastNorthReset != northResets {
            context.coordinator.lastNorthReset = northResets
            if m.userTrackingMode == .followWithHeading { m.setUserTrackingMode(.follow, animated: false) }
            let cam = m.camera.copy() as! MKMapCamera
            cam.heading = 0
            m.setCamera(cam, animated: true)
        }
        m.showsUserLocation = canShowUser
        if canShowUser, m.userTrackingMode != trackingMode {
            m.setUserTrackingMode(trackingMode, animated: true)
        }

        // One OpenTopoMap overlay at all times; re-added after a download or delete to reload tiles.
        let existing = m.overlays.compactMap { $0 as? OfflineTileOverlay }
        if existing.isEmpty || context.coordinator.lastVersion != areasVersion {
            context.coordinator.lastVersion = areasVersion
            existing.forEach { m.removeOverlay($0) }
            m.addOverlay(OfflineTileOverlay(areas: store, cache: cache, fetch: tileFetch), level: .aboveLabels)
        }

        // Pin: only touched when the target or its label actually changes.
        if context.coordinator.lastTarget != target || context.coordinator.lastTitle != targetTitle {
            context.coordinator.lastTarget = target
            context.coordinator.lastTitle = targetTitle
            m.annotations.compactMap { $0 as? TargetAnnotation }.forEach { m.removeAnnotation($0) }
            if let t = target { m.addAnnotation(TargetAnnotation(t, title: targetTitle)) }
        }
        context.coordinator.refreshLine(m)
        context.coordinator.refreshHeading(m)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapView
        var lastVersion = -1
        var lastNorthReset = 0
        var lastTarget: Coordinate?
        var lastTitle = ""
        private var lineEnds: (CLLocationCoordinate2D, Coordinate)?
        private var centred = false
        private var headingKey: String?
        /// Where and which way the heading line was last drawn from.
        private var headingDrawn: (start: Coordinate, heading: Double)?
        init(_ p: MapView) { parent = p }

        @objc func longPress(_ g: UILongPressGestureRecognizer) {
            guard g.state == .began, let m = g.view as? MKMapView else { return }
            let c = m.convert(g.location(in: m), toCoordinateFrom: m)
            parent.onLongPress(Coordinate(lat: c.latitude, lon: c.longitude))
        }

        func mapView(_ m: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let t = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: t) }
            if let l = overlay as? HeadingLine {
                let r = MKPolylineRenderer(polyline: l)
                r.strokeColor = .systemYellow; r.lineWidth = 4
                return r
            }
            if let l = overlay as? MKPolyline {
                let r = MKPolylineRenderer(polyline: l)
                r.strokeColor = .systemRed; r.lineWidth = 2; r.lineDashPattern = [5, 5]
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        /// Flat target: a red ring with a red centre dot, same flat style as the position arrow.
        static let targetImage: UIImage = {
            // Same red as the Stop button on the navigation screen (SwiftUI .red = systemRed).
            let red = UIColor.systemRed
            let size = CGSize(width: 30, height: 30)
            return UIGraphicsImageRenderer(size: size).image { _ in
                red.setStroke()
                let ring = UIBezierPath(ovalIn: CGRect(x: 3, y: 3, width: 24, height: 24))
                ring.lineWidth = 5
                ring.stroke()
                red.setFill()
                UIBezierPath(ovalIn: CGRect(x: 11, y: 11, width: 8, height: 8)).fill()
            }.withRenderingMode(.alwaysOriginal)
        }()

        func mapView(_ m: MKMapView, viewFor a: MKAnnotation) -> MKAnnotationView? {
            if a is MKUserLocation {
                let v = m.dequeueReusableAnnotationView(withIdentifier: PositionArrowView.id)
                    ?? PositionArrowView(annotation: a, reuseIdentifier: PositionArrowView.id)
                (v as? PositionArrowView)?.point(heading: parent.heading, mapHeading: m.camera.heading)
                return v
            }
            if let l = a as? HeadingLabelAnnotation {
                let v = MKAnnotationView(annotation: a, reuseIdentifier: nil)
                let label = UILabel()
                label.text = l.text
                label.font = .systemFont(ofSize: 13, weight: .bold)
                label.textColor = .black
                label.backgroundColor = UIColor.systemYellow.withAlphaComponent(0.9)
                label.layer.cornerRadius = 6; label.layer.masksToBounds = true
                label.textAlignment = .center
                label.sizeToFit()
                label.frame = label.frame.insetBy(dx: -6, dy: -2)
                // A small dot on the line marks the exact point the distance is measured to;
                // the label sits just above it.
                let dotSize: CGFloat = 8, gap: CGFloat = 3
                let w = label.frame.width, h = label.frame.height + gap + dotSize
                label.frame.origin = .zero
                let dot = UIView(frame: CGRect(x: (w - dotSize) / 2, y: h - dotSize, width: dotSize, height: dotSize))
                dot.backgroundColor = UIColor.systemYellow
                dot.layer.cornerRadius = dotSize / 2
                v.addSubview(label)
                v.addSubview(dot)
                v.frame = CGRect(x: 0, y: 0, width: w, height: h)
                v.centerOffset = CGPoint(x: 0, y: -(h / 2 - dotSize / 2))
                v.canShowCallout = false
                return v
            }
            guard a is TargetAnnotation else { return nil }
            let v = m.dequeueReusableAnnotationView(withIdentifier: "target")
                ?? MKAnnotationView(annotation: a, reuseIdentifier: "target")
            v.annotation = a
            v.image = Self.targetImage
            v.canShowCallout = false
            v.isAccessibilityElement = true
            v.accessibilityLabel = a.title ?? "Target"
            return v
        }

        func mapView(_ m: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {
            DispatchQueue.main.async { self.parent.onTrackingChange(mode) }
        }

        func mapView(_ m: MKMapView, didUpdate u: MKUserLocation) {
            refreshHeading(m)
            if !centred, let l = u.location, l.horizontalAccuracy >= 0 {
                centred = true
                m.setRegion(MKCoordinateRegion(center: l.coordinate,
                            span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)), animated: false)
            }
            refreshLine(m)
        }

        func mapViewDidChangeVisibleRegion(_ m: MKMapView) {
            refreshHeading(m)
            refreshLine(m)        // zooming in can make an old start point visibly off
            if let v = m.view(for: m.userLocation) as? PositionArrowView {
                v.point(heading: parent.heading, mapHeading: m.camera.heading)
            }
        }

        /// Turns the arrow, and redraws the heading line with its labels only when it moved
        /// (about 2 degrees or 10 m) or its length changed.
        func refreshHeading(_ m: MKMapView) {
            if let v = m.view(for: m.userLocation) as? PositionArrowView {
                v.point(heading: parent.heading, mapHeading: m.camera.heading)
            }
            guard parent.headingLine, let h = parent.heading,
                  let u = m.userLocation.location?.coordinate else {
                clearHeadingLine(m); return
            }
            // 45% of the screen's short side, so the line looks the same size at every zoom
            // and stays on screen whichever way it points.
            guard m.bounds.width > 0 else { return }
            let metresPerPoint = m.visibleMapRect.size.width / Double(m.bounds.width)
                * MKMetersPerMapPointAtLatitude(u.latitude)
            let metres = max(10, metresPerPoint * Double(min(m.bounds.width, m.bounds.height)) * 0.45)
            // Redraw when the length or language changed, the heading turned more than half a
            // degree, or the marker moved more than half a screen point: the line must leave the
            // middle of the arrow at every zoom (#15). It used to wait for ~10 m and 2 degrees.
            let me = Coordinate(lat: u.latitude, lon: u.longitude)
            let key = "\(Int((log(metres) * 40).rounded()))|\(parent.lang.rawValue)"
            if key == headingKey, let d = headingDrawn,
               abs(Geo.courseError(heading: d.heading, bearing: h)) <= 0.5,
               !Geo.lineStartMoved(from: d.start, to: me, metresPerPoint: metresPerPoint) {
                return
            }
            headingKey = key
            headingDrawn = (me, h)
            m.overlays.compactMap { $0 as? HeadingLine }.forEach { m.removeOverlay($0) }
            m.annotations.compactMap { $0 as? HeadingLabelAnnotation }.forEach { m.removeAnnotation($0) }
            let mid = Geo.destination(from: me, bearing: h, metres: metres / 2)
            let end = Geo.destination(from: me, bearing: h, metres: metres)
            DispatchQueue.main.async { self.parent.onHeadingLineEnd((end, metres, h)) }
            var pts = [u, CLLocationCoordinate2D(latitude: end.lat, longitude: end.lon)]
            m.addOverlay(HeadingLine(coordinates: &pts, count: 2), level: .aboveLabels)
            let deg = String(format: "%03d°", Int(h.rounded()) % 360)
            m.addAnnotation(HeadingLabelAnnotation(mid, text: parent.lang.formatDistance(metres / 2)))
            m.addAnnotation(HeadingLabelAnnotation(end, text: parent.lang.formatDistance(metres) + " · " + deg))
        }

        private func clearHeadingLine(_ m: MKMapView) {
            guard headingKey != nil else { return }
            headingKey = nil
            headingDrawn = nil
            DispatchQueue.main.async { self.parent.onHeadingLineEnd(nil) }
            m.overlays.compactMap { $0 as? HeadingLine }.forEach { m.removeOverlay($0) }
            m.annotations.compactMap { $0 as? HeadingLabelAnnotation }.forEach { m.removeAnnotation($0) }
        }

        /// Reports the visible area once a pan or zoom ends, not on every frame.
        func mapView(_ m: MKMapView, regionDidChangeAnimated animated: Bool) {
            let r = m.region
            let region = MapRegion(centerLat: r.center.latitude, centerLon: r.center.longitude,
                                   spanLat: r.span.latitudeDelta, spanLon: r.span.longitudeDelta)
            let heading = m.camera.heading
            DispatchQueue.main.async {
                self.parent.onRegionChange(region)
                self.parent.onRotationChange(heading)
            }
        }

        /// Redraws the line only when the target changes or the user has moved more than 5 m.
        func refreshLine(_ m: MKMapView) {
            let user = m.userLocation.location?.coordinate
            guard let t = parent.target, let u = user else {
                if lineEnds != nil {
                    m.overlays.compactMap { $0 as? MKPolyline }.filter { !($0 is HeadingLine) }.forEach { m.removeOverlay($0) }
                    lineEnds = nil
                }
                return
            }
            // Redraw once the marker moved more than half a screen point (was: 5 m at any zoom).
            let metresPerPoint = m.bounds.width > 0
                ? m.visibleMapRect.size.width / Double(m.bounds.width) * MKMetersPerMapPointAtLatitude(u.latitude)
                : 1
            if let (pu, pt) = lineEnds, pt == t,
               !Geo.lineStartMoved(from: Coordinate(lat: pu.latitude, lon: pu.longitude),
                                   to: Coordinate(lat: u.latitude, lon: u.longitude),
                                   metresPerPoint: metresPerPoint) {
                return
            }
            m.overlays.compactMap { $0 as? MKPolyline }.filter { !($0 is HeadingLine) }.forEach { m.removeOverlay($0) }
            var pts = [u, CLLocationCoordinate2D(latitude: t.lat, longitude: t.lon)]
            m.addOverlay(MKPolyline(coordinates: &pts, count: 2), level: .aboveLabels)
            lineEnds = (u, t)
        }
    }
}
