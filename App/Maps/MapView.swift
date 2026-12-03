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

extension MKMapView {
    /// Map points per screen point, measured along the screen itself, so it stays the same when
    /// the map turns. `visibleMapRect` is the north-up box around the turned screen: it grows as
    /// the map turns (about 2.2x at 90° on a phone), which made the heading line's distances
    /// change with the heading (#26). 0 before the view has a size.
    var mapPointsPerScreenPoint: Double {
        guard bounds.width > 0 else { return 0 }
        let y = bounds.midY
        let a = MKMapPoint(convert(CGPoint(x: bounds.minX, y: y), toCoordinateFrom: self))
        let b = MKMapPoint(convert(CGPoint(x: bounds.maxX, y: y), toCoordinateFrom: self))
        return hypot(b.x - a.x, b.y - a.y) / Double(bounds.width)
    }

    /// Metres per screen point at `latitude`; see `mapPointsPerScreenPoint`.
    func metresPerScreenPoint(atLatitude latitude: Double) -> Double {
        mapPointsPerScreenPoint * MKMetersPerMapPointAtLatitude(latitude)
    }
}

/// One plain polygon over the whole world, drawn under the topo tiles.
final class TopoBackground: MKPolygon {
    /// Close to OpenTopoMap's own empty land colour, so a missing tile looks like a calm gap.
    static let colour = UIColor(red: 0.95, green: 0.94, blue: 0.92, alpha: 1)
    static func world() -> TopoBackground {
        let w = MKMapRect.world
        var pts = [MKMapPoint(x: w.minX, y: w.minY), MKMapPoint(x: w.maxX, y: w.minY),
                   MKMapPoint(x: w.maxX, y: w.maxY), MKMapPoint(x: w.minX, y: w.maxY)]
        return TopoBackground(points: &pts, count: pts.count)
    }
}

/// My position on the map: the yellow navigation arrow, turned to my heading, with the heading
/// line drawn inside the same view. MapKit moves this one view on every location update, so the
/// line can never lag behind or start beside the arrow, even when a weak GPS signal jumps (#23).
final class PositionArrowView: MKAnnotationView {
    static let id = "positionArrow"
    /// Turns with the heading: the line, its two dots and the arrow on top.
    private let rotor = UIView()
    private let arrow = UIImageView(image: PositionArrowView.arrowImage())
    private let line = CAShapeLayer()
    private let midDot = PositionArrowView.makeDot(), endDot = PositionArrowView.makeDot()
    /// The distance labels stay upright, so they sit outside the rotor and follow its dots.
    private let midLabel = PositionArrowView.makeLabel(), endLabel = PositionArrowView.makeLabel()
    private var angle: CGFloat = 0
    /// Heading line length in screen points; 0 = no line.
    private var length: CGFloat = 0

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        let size = arrow.bounds.size
        frame = CGRect(origin: .zero, size: size)
        clipsToBounds = false
        rotor.bounds = CGRect(origin: .zero, size: size)
        rotor.center = CGPoint(x: size.width / 2, y: size.height / 2)
        rotor.isUserInteractionEnabled = false
        line.strokeColor = UIColor.systemYellow.cgColor
        line.lineWidth = 4
        rotor.layer.addSublayer(line)
        rotor.addSubview(midDot)
        rotor.addSubview(endDot)
        arrow.center = rotor.center
        rotor.addSubview(arrow)
        addSubview(rotor)
        addSubview(midLabel)
        addSubview(endLabel)
        canShowCallout = false
        isAccessibilityElement = true
        accessibilityLabel = "My position"
        zPriority = .max
        setLine(nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    private static func makeDot() -> UIView {
        // A small dot on the line marks the exact point a distance is measured to.
        let d = UIView(frame: CGRect(x: 0, y: 0, width: 8, height: 8))
        d.backgroundColor = .systemYellow
        d.layer.cornerRadius = 4
        return d
    }

    private static func makeLabel() -> UILabel {
        let l = UILabel()
        l.font = .systemFont(ofSize: 13, weight: .bold)
        l.textColor = .black
        l.backgroundColor = UIColor.systemYellow.withAlphaComponent(0.9)
        l.layer.cornerRadius = 6
        l.layer.masksToBounds = true
        l.textAlignment = .center
        return l
    }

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
        angle = CGFloat(((heading ?? 0) - mapHeading) * .pi / 180)
        rotor.transform = CGAffineTransform(rotationAngle: angle)
        placeLabels()
    }

    /// Shows the heading line `points` long on screen with its two distance labels; nil hides it.
    func setLine(_ l: (points: CGFloat, midText: String, endText: String)?) {
        let shown = l != nil && l!.points > 0
        for v in [midDot, endDot, midLabel, endLabel] as [UIView] { v.isHidden = !shown }
        line.isHidden = !shown
        guard let l, shown else { length = 0; return }
        if l.points != length {
            length = l.points
            let c = CGPoint(x: rotor.bounds.midX, y: rotor.bounds.midY)
            let p = UIBezierPath()
            p.move(to: c)
            p.addLine(to: CGPoint(x: c.x, y: c.y - length))
            CATransaction.begin()
            CATransaction.setDisableActions(true)   // no implied animation of the path
            line.path = p.cgPath
            CATransaction.commit()
            midDot.center = CGPoint(x: c.x, y: c.y - length / 2)
            endDot.center = CGPoint(x: c.x, y: c.y - length)
        }
        Self.set(midLabel, l.midText)
        Self.set(endLabel, l.endText)
        placeLabels()
    }

    private static func set(_ label: UILabel, _ text: String) {
        guard label.text != text else { return }
        label.text = text
        let s = label.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        label.bounds = CGRect(x: 0, y: 0, width: s.width + 12, height: s.height + 4)
    }

    /// Each label sits just above its dot, wherever the turned line puts that dot.
    private func placeLabels() {
        let c = CGPoint(x: bounds.midX, y: bounds.midY)
        for (label, d) in [(midLabel, length / 2), (endLabel, length)] {
            let dot = CGPoint(x: c.x + d * sin(angle), y: c.y - d * cos(angle))
            label.center = CGPoint(x: dot.x, y: dot.y - 4 - 3 - label.bounds.height / 2)
        }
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
        // Under the topo tiles: where a tile is missing or still loading, this plain colour
        // shows, never Apple's map (#16).
        m.insertOverlay(TopoBackground.world(), at: 0, level: .aboveLabels)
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
            let o = OfflineTileOverlay(areas: store, cache: cache, fetch: tileFetch)
            o.onLoadFailed = { [weak coordinator = context.coordinator, weak m] in
                DispatchQueue.main.async { if let m { coordinator?.retryTilesSoon(m) } }
            }
            m.addOverlay(o, level: .aboveLabels)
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
        /// Tile retry after a failed load: one pending at a time, waiting longer after each try.
        private var retryPending = false
        private var retryRound = 0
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
            if let b = overlay as? TopoBackground {
                let r = MKPolygonRenderer(polygon: b)
                r.fillColor = TopoBackground.colour
                r.lineWidth = 0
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
                DispatchQueue.main.async { self.refreshHeading(m) }   // the line, once the view is on the map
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
            refreshHeading(m)     // also turns the arrow with the map
            refreshLine(m)        // zooming in can make an old start point visibly off
        }

        /// Turns the arrow and sizes the heading line drawn inside it. The line is part of the
        /// arrow's view, so MapKit moves both together on every location update (#23); it used to
        /// be a map overlay, redrawn later than the arrow moved.
        func refreshHeading(_ m: MKMapView) {
            let v = m.view(for: m.userLocation) as? PositionArrowView
            v?.point(heading: parent.heading, mapHeading: m.camera.heading)
            guard parent.headingLine, let h = parent.heading,
                  let u = m.userLocation.location?.coordinate, m.bounds.width > 0 else {
                v?.setLine(nil)
                reportHeadingEnd(nil)
                return
            }
            // 45% of the screen's short side, so the line looks the same size at every zoom
            // and stays on screen whichever way it points.
            let metresPerPoint = m.metresPerScreenPoint(atLatitude: u.latitude)
            guard metresPerPoint > 0 else { return }
            let metres = max(10, metresPerPoint * Double(min(m.bounds.width, m.bounds.height)) * 0.45)
            let deg = String(format: "%03d°", Int(h.rounded()) % 360)
            v?.setLine((points: CGFloat(metres / metresPerPoint),
                        midText: parent.lang.formatDistance(metres / 2),
                        endText: parent.lang.formatDistance(metres) + " · " + deg))
            reportHeadingEnd((Coordinate(lat: u.latitude, lon: u.longitude), metres, h, metresPerPoint))
        }

        /// Tells the screen where the heading line ends, for "Set target". Only when the length
        /// changed, the heading turned more than half a degree or the start moved more than half
        /// a screen point, so SwiftUI is not asked to redraw on every frame.
        private func reportHeadingEnd(_ e: (start: Coordinate, metres: Double, heading: Double, metresPerPoint: Double)?) {
            guard let e else {
                guard headingKey != nil else { return }
                headingKey = nil
                headingDrawn = nil
                DispatchQueue.main.async { self.parent.onHeadingLineEnd(nil) }
                return
            }
            let key = "\(Int((log(e.metres) * 40).rounded()))"
            if key == headingKey, let d = headingDrawn,
               abs(Geo.courseError(heading: d.heading, bearing: e.heading)) <= 0.5,
               !Geo.lineStartMoved(from: d.start, to: e.start, metresPerPoint: e.metresPerPoint) {
                return
            }
            headingKey = key
            headingDrawn = (e.start, e.heading)
            let end = Geo.destination(from: e.start, bearing: e.heading, metres: e.metres)
            DispatchQueue.main.async { self.parent.onHeadingLineEnd((end, e.metres, e.heading)) }
        }

        /// Reports the visible area once a pan or zoom ends, not on every frame.
        func mapView(_ m: MKMapView, regionDidChangeAnimated animated: Bool) {
            limitZoom(m)
            retryRound = 0
            let r = m.region
            let region = MapRegion(centerLat: r.center.latitude, centerLon: r.center.longitude,
                                   spanLat: r.span.latitudeDelta, spanLon: r.span.longitudeDelta)
            let heading = m.camera.heading
            DispatchQueue.main.async {
                self.parent.onRegionChange(region)
                self.parent.onRotationChange(heading)
            }
        }

        /// Keeps the user from pinching past `OfflineTileOverlay.maxUserZoom`. MapKit's zoom limit is
        /// a camera distance, which maps to a different zoom at each latitude, so it is set from
        /// the zoom the map shows now. Measured across the screen, so map rotation does not matter.
        private func limitZoom(_ m: MKMapView) {
            let mapPointsPerPoint = m.mapPointsPerScreenPoint
            guard mapPointsPerPoint > 0 else { return }
            let zoom = log2(MKMapSize.world.width / (256 * mapPointsPerPoint))
            let minDistance = m.camera.centerCoordinateDistance * pow(2, zoom - OfflineTileOverlay.maxUserZoom)
            let current = m.cameraZoomRange.minCenterCoordinateDistance
            guard abs(minDistance - current) > current * 0.05,
                  let range = MKMapView.CameraZoomRange(minCenterCoordinateDistance: minDistance) else { return }
            m.setCameraZoomRange(range, animated: true)
        }

        /// MapKit never asks again for a tile that failed. Some time after a failure the tiles
        /// are reloaded, waiting longer each round until the map is moved (#18).
        func retryTilesSoon(_ m: MKMapView) {
            guard !retryPending, OfflineTileOverlay.reachability.isOnline else { return }
            retryPending = true
            let delay = min(60, 5 * pow(2, Double(retryRound)))
            retryRound += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak m] in
                self?.retryPending = false
                guard let m, let o = m.overlays.first(where: { $0 is OfflineTileOverlay }) else { return }
                (m.renderer(for: o) as? MKTileOverlayRenderer)?.reloadData()
            }
        }

        /// Redraws the line only when the target changes or the user has moved more than 5 m.
        func refreshLine(_ m: MKMapView) {
            let user = m.userLocation.location?.coordinate
            guard let t = parent.target, let u = user else {
                if lineEnds != nil {
                    m.overlays.compactMap { $0 as? MKPolyline }.forEach { m.removeOverlay($0) }
                    lineEnds = nil
                }
                return
            }
            // Redraw once the marker moved more than half a screen point (was: 5 m at any zoom).
            let measured = m.metresPerScreenPoint(atLatitude: u.latitude)
            let metresPerPoint = measured > 0 ? measured : 1
            if let (pu, pt) = lineEnds, pt == t,
               !Geo.lineStartMoved(from: Coordinate(lat: pu.latitude, lon: pu.longitude),
                                   to: Coordinate(lat: u.latitude, lon: u.longitude),
                                   metresPerPoint: metresPerPoint) {
                return
            }
            m.overlays.compactMap { $0 as? MKPolyline }.forEach { m.removeOverlay($0) }
            var pts = [u, CLLocationCoordinate2D(latitude: t.lat, longitude: t.lon)]
            m.addOverlay(MKPolyline(coordinates: &pts, count: 2), level: .aboveLabels)
            lineEnds = (u, t)
        }
    }
}
