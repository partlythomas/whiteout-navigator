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
    var onLongPress: (Coordinate) -> Void
    var onRegionChange: (MapRegion) -> Void
    var onTrackingChange: (MKUserTrackingMode) -> Void = { _ in }
    /// Where the map opens: the last viewed area (R1.1).
    var initialRegion: MapRegion = .firstLaunch
    /// Tile network fetch; nil = OpenTopoMap. UI tests pass an offline stub.
    var tileFetch: OfflineTileOverlay.Fetch? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView()
        m.delegate = context.coordinator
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
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapView
        var lastVersion = -1
        var lastTarget: Coordinate?
        var lastTitle = ""
        private var lineEnds: (CLLocationCoordinate2D, Coordinate)?
        private var centred = false
        init(_ p: MapView) { parent = p }

        @objc func longPress(_ g: UILongPressGestureRecognizer) {
            guard g.state == .began, let m = g.view as? MKMapView else { return }
            let c = m.convert(g.location(in: m), toCoordinateFrom: m)
            parent.onLongPress(Coordinate(lat: c.latitude, lon: c.longitude))
        }

        func mapView(_ m: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let t = overlay as? MKTileOverlay { return MKTileOverlayRenderer(tileOverlay: t) }
            if let l = overlay as? MKPolyline {
                let r = MKPolylineRenderer(polyline: l)
                r.strokeColor = .systemRed; r.lineWidth = 3; r.lineDashPattern = [6, 6]
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ m: MKMapView, viewFor a: MKAnnotation) -> MKAnnotationView? {
            guard a is TargetAnnotation else { return nil }
            let v = MKMarkerAnnotationView(annotation: a, reuseIdentifier: "target")
            v.markerTintColor = .systemRed
            v.glyphImage = UIImage(systemName: "flag.fill")
            return v
        }

        func mapView(_ m: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {
            DispatchQueue.main.async { self.parent.onTrackingChange(mode) }
        }

        func mapView(_ m: MKMapView, didUpdate u: MKUserLocation) {
            if !centred, let l = u.location, l.horizontalAccuracy >= 0 {
                centred = true
                m.setRegion(MKCoordinateRegion(center: l.coordinate,
                            span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)), animated: false)
            }
            refreshLine(m)
        }

        /// Reports the visible area once a pan or zoom ends, not on every frame.
        func mapView(_ m: MKMapView, regionDidChangeAnimated animated: Bool) {
            let r = m.region
            let region = MapRegion(centerLat: r.center.latitude, centerLon: r.center.longitude,
                                   spanLat: r.span.latitudeDelta, spanLon: r.span.longitudeDelta)
            DispatchQueue.main.async { self.parent.onRegionChange(region) }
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
            if let (pu, pt) = lineEnds, pt == t,
               Geo.distance(Coordinate(lat: pu.latitude, lon: pu.longitude), Coordinate(lat: u.latitude, lon: u.longitude)) < 5 {
                return
            }
            m.overlays.compactMap { $0 as? MKPolyline }.forEach { m.removeOverlay($0) }
            var pts = [u, CLLocationCoordinate2D(latitude: t.lat, longitude: t.lon)]
            m.addOverlay(MKPolyline(coordinates: &pts, count: 2), level: .aboveLabels)
            lineEnds = (u, t)
        }
    }
}
