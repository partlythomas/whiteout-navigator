import Foundation

/// Feeds samples to an engine and records the cues (design section 13).
public enum SampleReplay {
    public static func run(samples: [Sample], target: Coordinate,
                           settings: GuidanceSettings = GuidanceSettings())
        -> [(time: Date, cue: Cue)] {
        var engine = GuidanceEngine()
        var out: [(Date, Cue)] = []
        for s in samples {
            for c in engine.process(s, target: target, settings: settings) { out.append((s.time, c)) }
        }
        return out.map { (time: $0.0, cue: $0.1) }
    }

    /// Reads <trkpt lat lon><time> points and derives speed and course between them.
    public static func samples(fromGPX data: Data) -> [Sample] {
        final class P: NSObject, XMLParserDelegate {
            var pts: [(Coordinate, Date)] = []
            var cur: Coordinate?; var text = ""
            let iso = ISO8601DateFormatter()
            func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?,
                        qualifiedName: String?, attributes a: [String: String] = [:]) {
                if e == "trkpt", let la = a["lat"].flatMap(Double.init), let lo = a["lon"].flatMap(Double.init) {
                    cur = Coordinate(lat: la, lon: lo)
                }
                text = ""
            }
            func parser(_ p: XMLParser, foundCharacters s: String) { text += s }
            func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
                if e == "time", let c = cur, let d = iso.date(from: text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    pts.append((c, d)); cur = nil
                }
            }
        }
        let p = P(); let x = XMLParser(data: data); x.delegate = p; x.parse()
        var out: [Sample] = []
        for (i, pt) in p.pts.enumerated() {
            var speed = 0.0; var course: Double?
            if i > 0 {
                let prev = p.pts[i - 1]; let dt = pt.1.timeIntervalSince(prev.1)
                if dt > 0 {
                    speed = Geo.distance(prev.0, pt.0) / dt
                    course = Geo.bearing(from: prev.0, to: pt.0)
                }
            }
            out.append(Sample(time: pt.1, position: pt.0, speed: speed, course: course))
        }
        return out
    }
}
