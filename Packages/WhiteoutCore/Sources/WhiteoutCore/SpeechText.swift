import Foundation

/// Every phrase the app can speak, in English and Norwegian (R8.3, R8.4, R11).
public enum SpeechText {
    /// Spoken turn cues are at least this far apart, so the phrases do not run together.
    public static let minTurnGapSeconds = 3.0

    public static func targetReached(_ L: Language = .english) -> String { L.t("Target reached", "Målet er nådd") }
    public static func noPosition(_ L: Language = .english) -> String { L.t("No position yet", "Ingen posisjon ennå") }
    public static func noGPS(_ L: Language = .english) -> String { L.t("No GPS signal", "Ingen GPS-signal") }

    public static func roundedMetres(_ d: Double) -> Int { Int((d / 10).rounded() * 10) }

    /// The language to SPEAK in (R11.3): the chosen one when the phone has a voice for it,
    /// otherwise English, so an English voice never reads Norwegian words.
    public static func speechLanguage(for L: Language, hasVoice: (String) -> Bool) -> Language {
        hasVoice(L.voiceCode) ? L : .english
    }

    /// Distance rounded to 10 m, e.g. "340 metres" / "340 meter".
    public static func distance(_ metres: Double, _ L: Language = .english) -> String {
        "\(roundedMetres(metres)) \(L.t("metres", "meter"))"
    }

    /// Text for a cue in speech mode, or nil to keep the tone.
    /// `error` is the current signed course error in degrees, used for turn cues.
    public static func text(for cue: Cue, error: Double?, language L: Language = .english) -> String? {
        switch cue {
        case .turn(let side, _):
            let deg = Int(((error.map(abs) ?? 0) / 5).rounded() * 5)
            let word = side == .left ? L.t("Left", "Venstre") : L.t("Right", "Høyre")
            return deg > 0 ? "\(word) \(deg)" : word
        case .turnAround: return L.t("Turn around", "Snu")
        case .backOnCourse: return L.t("On course", "På kurs")
        case .standingStill: return L.t("Standing still", "Står stille")
        case .directionUnreliable: return L.t("Direction unreliable", "Usikker retning")
        case .signalLost: return L.t("GPS signal lost", "Mistet GPS-signal")
        case .signalRestored: return L.t("GPS signal back", "GPS-signal tilbake")
        case .lowAccuracy: return L.t("Low GPS accuracy", "Dårlig GPS-nøyaktighet")
        case .guidanceStarted: return L.t("Navigation started", "Navigasjon startet")
        case .guidanceStopped: return L.t("Navigation stopped", "Navigasjon stoppet")
        case .distanceCall(let m): return distance(Double(m), L)
        case .targetReached: return targetReached(L)
        case .nearTarget: return L.t("Nearly there", "Nesten fremme")
        case .arrived: return nil            // the arrival tone is followed by "Target reached"
        case .onCourseTick: return nil       // a spoken word every 10 s would be too much
        case .speak(let s): return s
        }
    }

    /// What to say for `cue` under `style`, or nil to play its tone instead.
    /// Distance calls, "Target reached" and free text are spoken in both styles.
    public static func spoken(_ cue: Cue, style: CueStyle, error: Double?, language L: Language) -> String? {
        switch cue {
        case .speak, .distanceCall, .targetReached, .nearTarget: return text(for: cue, error: error, language: L)
        default: return style == .speech ? text(for: cue, error: error, language: L) : nil
        }
    }

    /// One example of every spoken phrase, for the Test sounds screen.
    /// "Say direction" texts come from the real engine, so they always match what guidance says.
    public static func examples(_ L: Language = .english) -> [(label: String, text: String)] {
        var out: [(String, String)] = []
        let turns: [(String, Cue, Double)] = [
            (L.t("Left, small", "Venstre, liten"), .turn(.left, .small), -20),
            (L.t("Left, medium", "Venstre, middels"), .turn(.left, .medium), -45),
            (L.t("Left, large", "Venstre, stor"), .turn(.left, .large), -80),
            (L.t("Right, small", "Høyre, liten"), .turn(.right, .small), 20),
            (L.t("Right, medium", "Høyre, middels"), .turn(.right, .medium), 45),
            (L.t("Right, large", "Høyre, stor"), .turn(.right, .large), 80),
        ]
        for (label, cue, err) in turns { out.append((label, text(for: cue, error: err, language: L)!)) }
        let others: [(String, Cue)] = [
            (L.t("Turn around", "Snu"), .turnAround),
            (L.t("Back on course", "Tilbake på kurs"), .backOnCourse),
            (L.t("Standing still", "Står stille"), .standingStill),
            (L.t("Direction unreliable", "Usikker retning"), .directionUnreliable),
            (L.t("Signal lost", "Mistet signal"), .signalLost),
            (L.t("Signal restored", "Signal tilbake"), .signalRestored),
            (L.t("Low accuracy", "Dårlig nøyaktighet"), .lowAccuracy),
            (L.t("Navigation started", "Navigasjon startet"), .guidanceStarted),
            (L.t("Navigation stopped", "Navigasjon stoppet"), .guidanceStopped),
            (L.t("Distance call", "Avstand"), .distanceCall(800)),
            (L.t("Nearly there", "Nesten fremme"), .nearTarget),
            (L.t("Arrived", "Fremme"), .targetReached),
        ]
        for (label, cue) in others { out.append((label, text(for: cue, error: nil, language: L)!)) }

        // "Say direction" answers, made by the engine for a target 340 m due north.
        let here = Coordinate(lat: 61.5, lon: 8.5)
        let target = Coordinate(lat: here.lat + 340 / 111_195, lon: here.lon)
        let engine = GuidanceEngine()
        func say(_ s: Sample) -> String {
            if case .speak(let t) = engine.describe(s, target: target, language: L) { return t }
            return ""
        }
        func heading(_ err: Double) -> Sample {
            Sample(time: Date(), position: here, speed: 2, course: Geo.normalize360(-err))
        }
        let sd = L.t("Say direction", "Si retning")
        out.append(("\(sd): \(L.t("left", "venstre"))", say(heading(-20))))
        out.append(("\(sd): \(L.t("right", "høyre"))", say(heading(45))))
        out.append(("\(sd): \(L.t("on course", "på kurs"))", say(heading(0))))
        out.append(("\(sd): \(L.t("turn around", "snu"))", say(heading(170))))
        out.append(("\(sd): \(L.t("no compass", "uten kompass"))", say(Sample(time: Date(), position: here, speed: 0))))
        out.append(("\(sd): \(L.t("no GPS", "uten GPS"))", say(Sample(time: Date(), position: nil))))
        out.append(("\(sd): \(L.t("no position yet", "ingen posisjon"))", noPosition(L)))
        return out
    }
}
