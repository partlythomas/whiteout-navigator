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

/// MKMapView with the offline overlay, long-press to set the target, and a line to it.
struct MapView: UIViewRepresentable {
    let store: OfflineTileStore
    let hasAreas: Bool
    let areasVersion: Int
    let target: Coordinate?
    let targetTitle: String
    let canShowUser: Bool
    /// Follow mode set by the locate button; MapKit drops it to `.none` when the user pans.
    let trackingMode: MKUserTrackingMode
    var onLongPress: (Coordinate) -> Void
    var onRegionChange: (GeoBounds) -> Void
    var onTrackingChange: (MKUserTrackingMode) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView()
        m.delegate = context.coordinator
        m.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 61.5, longitude: 8.5),
                                      span: MKCoordinateSpan(latitudeDelta: 2, longitudeDelta: 2))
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

        let existing = m.overlays.compactMap { $0 as? OfflineTileOverlay }
        if hasAreas && existing.isEmpty {
            m.addOverlay(OfflineTileOverlay(store: store), level: .aboveLabels)
        } else if !hasAreas {
            existing.forEach { m.removeOverlay($0) }
        }
        if context.coordinator.lastVersion != areasVersion {
            context.coordinator.lastVersion = areasVersion
            existing.forEach { m.removeOverlay($0) }       // reload tiles after a download or delete
            if hasAreas { m.addOverlay(OfflineTileOverlay(store: store), level: .aboveLabels) }
        }

        m.annotations.compactMap { $0 as? TargetAnnotation }.forEach { m.removeAnnotation($0) }
        if let t = target { m.addAnnotation(TargetAnnotation(t, title: targetTitle)) }
        context.coordinator.refreshLine(m)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: MapView
        var lastVersion = -1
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

        func mapViewDidChangeVisibleRegion(_ m: MKMapView) {
            let r = m.region
            let b = GeoBounds(south: r.center.latitude - r.span.latitudeDelta / 2,
                              west: r.center.longitude - r.span.longitudeDelta / 2,
                              north: r.center.latitude + r.span.latitudeDelta / 2,
                              east: r.center.longitude + r.span.longitudeDelta / 2)
            DispatchQueue.main.async { self.parent.onRegionChange(b) }
        }

        func refreshLine(_ m: MKMapView) {
            m.overlays.compactMap { $0 as? MKPolyline }.forEach { m.removeOverlay($0) }
            guard let t = parent.target, let u = m.userLocation.location else { return }
            var pts = [u.coordinate, CLLocationCoordinate2D(latitude: t.lat, longitude: t.lon)]
            m.addOverlay(MKPolyline(coordinates: &pts, count: 2), level: .aboveLabels)
        }
    }
}
