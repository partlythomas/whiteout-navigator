// Covers: R4.1-R4.7, R5.1-R5.4, R6.1-R6.4, R7.1-R7.3, R8.5
import Testing
import Foundation
@testable import WhiteoutCore

private func run(_ e: inout GuidanceEngine, _ s: Sample,
                 _ settings: GuidanceSettings = GuidanceSettings()) -> [Cue] {
    e.process(s, target: target, settings: settings)
}

private func pos(_ metresLeft: Double) -> Coordinate {
    Coordinate(lat: 60.009 - metresLeft / 111_195, lon: 8)
}

@Suite struct SettingsTests {
    @Test func defaults() {
        let s = GuidanceSettings()
        #expect(s.deadBandDegrees == 10 && s.arrivalRadiusMetres == 25)
        #expect(s.distanceAnnounceMetres == 200 && s.cueStyle == .tones)
    }
    @Test func clamping() {
        var s = GuidanceSettings()
        s.deadBandDegrees = 1; s.arrivalRadiusMetres = 500; s.cueVolume = 3; s.distanceAnnounceMetres = 340
        let c = s.clamped()
        #expect(c.deadBandDegrees == 5 && c.arrivalRadiusMetres == 100)
        #expect(c.cueVolume == 1 && c.distanceAnnounceMetres == 200)
        s.deadBandDegrees = 99; s.distanceAnnounceMetres = nil
        #expect(s.clamped().deadBandDegrees == 30 && s.clamped().distanceAnnounceMetres == nil)
    }
    @Test func codableRoundTrip() throws {
        var s = GuidanceSettings(); s.cueStyle = .speech; s.language = .norwegian
        let back = try JSONDecoder().decode(GuidanceSettings.self, from: JSONEncoder().encode(s))
        #expect(back == s)
    }
}

@Suite struct SignalTests {
    @Test func lostAfter15sThenRestored() {
        var e = GuidanceEngine()
        _ = run(&e, moving(0, err: 0))
        #expect(run(&e, noFix(10)).isEmpty)
        #expect(run(&e, noFix(16)) == [.signalLost])
        #expect(run(&e, noFix(20)).isEmpty)
        #expect(run(&e, moving(21, err: 0)).first == .signalRestored)
    }
    @Test func lowAccuracyThrottled() {
        var e = GuidanceEngine()
        #expect(run(&e, moving(0, err: 20, acc: 80)) == [.lowAccuracy])
        #expect(run(&e, moving(30, err: 20, acc: 80)).isEmpty)
        #expect(run(&e, moving(61, err: 20, acc: 80)) == [.lowAccuracy])
    }
    @Test func accuracyAt50IsAccepted() {
        var e = GuidanceEngine()
        #expect(run(&e, moving(0, err: 20, acc: 50)) == [.turn(.right, .small)])
    }
}

@Suite struct ArrivalTests {
    @Test func arrivesAfterTwoAccurateFixesInsideRadius() {
        var e = GuidanceEngine()
        let near = pos(11)
        #expect(!run(&e, moving(0, err: 0, pos: near)).contains(.arrived))     // one fix is not enough
        #expect(run(&e, moving(1, err: 0, pos: near)) == [.arrived, .targetReached])
        #expect(e.arrived)
        #expect(run(&e, moving(2, err: 0, pos: near)).isEmpty)
    }
    @Test func oneJumpyFixDoesNotArrive() {
        var e = GuidanceEngine()
        // inside the 25 m radius, but each fix only good to 45 m: never counts as arrival
        for t in 0..<5 { #expect(!run(&e, moving(Double(t), err: 0, pos: pos(11), acc: 45)).contains(.arrived)) }
        // a single accurate fix inside, then one outside: the count starts over
        _ = run(&e, moving(5, err: 0, pos: pos(11)))
        _ = run(&e, moving(6, err: 0, pos: pos(60)))
        #expect(!run(&e, moving(7, err: 0, pos: pos(11))).contains(.arrived))
        #expect(!e.arrived)
    }
    @Test func signalLostRepeatsWhileLost() {
        var e = GuidanceEngine()
        _ = run(&e, moving(0, err: 0))
        var times: [Int] = []
        for t in 1...80 where run(&e, noFix(Double(t))).contains(.signalLost) { times.append(t) }
        #expect(times == [16, 46, 76])
        #expect(run(&e, moving(81, err: 0)).first == .signalRestored)
    }
    @Test func customRadius() {
        var s = GuidanceSettings(); s.arrivalRadiusMetres = 10
        var e = GuidanceEngine()
        #expect(!run(&e, moving(0, err: 0, pos: pos(22)), s).contains(.arrived))
    }
    @Test func announcesWhenCrossingInterval() {
        var s = GuidanceSettings(); s.distanceAnnounceMetres = 200
        var e = GuidanceEngine()
        #expect(!run(&e, moving(0, err: 0, pos: start), s).contains(where: isDistance))
        #expect(run(&e, moving(60, err: 0, pos: pos(790)), s).contains(.distanceCall(790)))
        #expect(!run(&e, moving(65, err: 0, pos: pos(780)), s).contains(where: isDistance))
    }
    @Test func announcementOff() {
        var s = GuidanceSettings(); s.distanceAnnounceMetres = nil
        var e = GuidanceEngine()
        _ = run(&e, moving(0, err: 0), s)
        #expect(!run(&e, moving(60, err: 0, pos: pos(700)), s).contains(where: isDistance))
    }
    @Test func hundredMetreInterval() {
        var s = GuidanceSettings(); s.distanceAnnounceMetres = 100
        var e = GuidanceEngine()
        _ = run(&e, moving(0, err: 0), s)
        #expect(run(&e, moving(30, err: 0, pos: pos(880)), s).contains(.distanceCall(880)))
    }
}

@Suite struct HeadingTests {
    @Test func usesGPSCourseWhenMoving() {
        var e = GuidanceEngine()
        let s = Sample(time: at(0), position: start, speed: 1, course: 0, compassHeading: 90, compassAccuracy: 5)
        #expect(run(&e, s) == [.onCourseTick])
    }
    @Test func usesCompassWhenSlow() {
        var e = GuidanceEngine()
        // compass 340 -> target is 20 deg to the right; GPS course 90 is ignored (too slow)
        let s = Sample(time: at(0), position: start, speed: 0.2, course: 90, compassHeading: 340, compassAccuracy: 5)
        #expect(run(&e, s) == [.turn(.right, .small)])
    }
    @Test func compassIsQuietOffScreen() {
        // Standing, compass says 20 deg off course: a turn cue on screen, nothing in a pocket.
        let slow = Sample(time: at(0), position: start, speed: 0.2, course: 90, compassHeading: 340, compassAccuracy: 5)
        var onScreen = GuidanceEngine()
        #expect(onScreen.process(slow, target: target, settings: GuidanceSettings()) == [.turn(.right, .small)])
        var pocket = GuidanceEngine()
        #expect(pocket.process(slow, target: target, settings: GuidanceSettings(), onScreen: false).isEmpty)
        // A bad compass is not reported off screen either, since it is not in use.
        let bad = Sample(time: at(0), position: start, speed: 0, compassHeading: 10, compassAccuracy: 40)
        var pocket2 = GuidanceEngine()
        #expect(pocket2.process(bad, target: target, settings: GuidanceSettings(), onScreen: false).isEmpty)
    }
    @Test func gpsCourseStillGuidesOffScreen() {
        var e = GuidanceEngine()
        let moving = Sample(time: at(0), position: start, speed: 2, course: 40, compassHeading: 0, compassAccuracy: 5)
        #expect(e.process(moving, target: target, settings: GuidanceSettings(), onScreen: false).count == 1)
    }
    @Test func unreliableCompassThrottled() {
        var e = GuidanceEngine()
        func bad(_ t: Double) -> Sample {
            Sample(time: at(t), position: start, speed: 0, compassHeading: 10, compassAccuracy: 40)
        }
        #expect(run(&e, bad(0)) == [.directionUnreliable])
        #expect(run(&e, bad(10)).isEmpty)
        #expect(run(&e, bad(31)) == [.directionUnreliable])
    }
    @Test func invalidCompassAccuracyIsUnreliable() {
        var e = GuidanceEngine()
        let s = Sample(time: at(0), position: start, speed: 0, compassHeading: 10, compassAccuracy: -1)
        #expect(run(&e, s) == [.directionUnreliable])
    }
    @Test func speedThresholdIsInclusive() {
        var e = GuidanceEngine()
        let s = Sample(time: at(0), position: start, speed: 0.5, course: 0)
        #expect(run(&e, s) == [.onCourseTick])
    }
}

@Suite struct CourseCueTests {
    private func firstCue(err: Double, band: Double = 10) -> Cue? {
        var s = GuidanceSettings(); s.deadBandDegrees = band
        var e = GuidanceEngine()
        return e.process(moving(0, err: err), target: target, settings: s).first
    }
    @Test func sideFollowsSign() {
        #expect(firstCue(err: 20) == .turn(.right, .small))
        #expect(firstCue(err: -20) == .turn(.left, .small))
    }
    @Test func boundaries() {
        #expect(firstCue(err: 9.9) == .onCourseTick)
        #expect(firstCue(err: 10.5) == .turn(.right, .small))
        #expect(firstCue(err: 29.5) == .turn(.right, .small))
        #expect(firstCue(err: 30.5) == .turn(.right, .medium))
        #expect(firstCue(err: 59.5) == .turn(.right, .medium))
        #expect(firstCue(err: 60.5) == .turn(.right, .large))
        #expect(firstCue(err: 149) == .turn(.right, .large))
        #expect(firstCue(err: 151) == .turnAround)
        #expect(firstCue(err: -151) == .turnAround)
    }
    @Test func customDeadBand() {
        #expect(firstCue(err: 20, band: 25) == .onCourseTick)
        #expect(firstCue(err: 8, band: 5) == .turn(.right, .small))
    }
    @Test func repeatIntervals() {
        func n(_ err: Double, _ times: [Double]) -> Int {
            var e = GuidanceEngine()
            return times.map { run(&e, moving($0, err: err)).count }.reduce(0, +)
        }
        #expect(n(20, [0, 1, 2, 2.5]) == 2)
        #expect(n(45, [0, 1, 1.5, 2.9]) == 2)
        #expect(n(80, [0, 0.5, 0.8, 1.0]) == 2)
        #expect(n(170, [0, 2, 3]) == 2)
    }
    @Test func backOnCourseOnceAndTickSpacing() {
        var e = GuidanceEngine()
        #expect(run(&e, moving(0, err: 30)) == [.turn(.right, .medium)])
        var all: [Cue] = []
        for i in 1...3 { all += run(&e, moving(Double(i) * 1.0, err: 0)) }
        #expect(all.filter { $0 == .backOnCourse }.count == 1)
        #expect(!all.contains(.onCourseTick))
        #expect(run(&e, moving(40, err: 0)) == [.onCourseTick])
        #expect(run(&e, moving(43, err: 0)).isEmpty)
        #expect(run(&e, moving(44, err: 0)) == [.onCourseTick])
    }
    @Test func tickEveryFourSecondsAndBackOnCourseOnlyAfterATurnCue() {
        var e = GuidanceEngine()
        // On course: the tick repeats every 4 s (0, 4, ... 28).
        let ticks = stride(from: 0.0, through: 30, by: 1).flatMap { run(&e, moving($0, err: 0)) }
        #expect(ticks == Array(repeating: .onCourseTick, count: 8))
        // Deviate for 2 s (#37), get a turn cue, come back: "back on course" once (#38).
        #expect(run(&e, moving(31, err: 30)).isEmpty)
        #expect(run(&e, moving(33, err: 30)).count == 1)
        #expect((34...36).flatMap { run(&e, moving(Double($0), err: 0)) } == [.backOnCourse])
        #expect(run(&e, moving(47, err: 0)) == [.onCourseTick])
    }
    @Test func shortJitterBlipPlaysNothing() {
        // On course, then one 1 s blip off course (GPS jitter), then back: only the usual
        // on-course ticks, no turn or back-on-course sound (#37)
        var e = GuidanceEngine()
        _ = run(&e, moving(0, err: 0))
        var all: [Cue] = []
        all += run(&e, moving(1, err: 40))
        all += run(&e, moving(2, err: 0))
        for t in 3...8 { all += run(&e, moving(Double(t), err: 0)) }
        #expect(all.allSatisfy { $0 == .onCourseTick })
    }
    @Test func lastingDeviationPlaysTurnAfterTwoSeconds() {
        var e = GuidanceEngine()
        _ = run(&e, moving(0, err: 0))
        #expect(run(&e, moving(1, err: 40)).isEmpty)
        #expect(run(&e, moving(2, err: 40)).isEmpty)
        #expect(run(&e, moving(3, err: 40)).count == 1)   // held 2 s: a turn cue
    }
    @Test func hysteresisStopsFlapping() {
        var e = GuidanceEngine()
        _ = run(&e, moving(0, err: 15))
        #expect(!run(&e, moving(1, err: 9)).contains(.backOnCourse))
    }
    @Test func firstSampleInsideBandIsNotBackOnCourse() {
        var e = GuidanceEngine()
        #expect(!run(&e, moving(0, err: 0)).contains(.backOnCourse))
    }
    @Test func wrapAroundSmoothing() {
        var e = GuidanceEngine()
        var cues: [Cue] = []
        for (i, c) in [359.0, 1, 359, 1, 359, 1].enumerated() {
            cues += run(&e, Sample(time: at(Double(i)), position: start, speed: 2, course: c))
        }
        #expect(!cues.contains(.turnAround))
        #expect(!cues.contains(where: isTurn))
    }
}

@Suite struct DescribeTests {
    private func say(err: Double) -> Cue {
        GuidanceEngine().describe(moving(0, err: err), target: target)
    }
    @Test func leftRightOnCourse() {
        #expect(say(err: -20) == .speak("Turn left, 20 degrees, 1000 metres"))
        #expect(say(err: 20) == .speak("Turn right, 20 degrees, 1000 metres"))
        #expect(say(err: 2) == .speak("On course, 1000 metres"))
        #expect(say(err: 170) == .speak("Turn around, 1000 metres"))
    }
    @Test func unreliableAndNoFix() {
        let e = GuidanceEngine()
        let s = Sample(time: at(0), position: start, speed: 0, compassHeading: 0, compassAccuracy: 90)
        #expect(e.describe(s, target: target) == .speak("Direction unreliable, 1000 metres"))
        #expect(e.describe(noFix(0), target: target) == .speak("No GPS signal"))
    }
}

// Covers: R5.5, R8.5
@Suite struct StillSignalTests {
    private func still(_ t: Double, speed: Double = 0) -> Sample {
        Sample(time: at(t), position: start, speed: speed, compassHeading: 0, compassAccuracy: 5)
    }
    private func on(_ seconds: Int) -> GuidanceSettings {
        var s = GuidanceSettings(); s.stillSignalEnabled = true; s.stillSignalSeconds = seconds; return s
    }
    private func count(_ samples: [Sample], _ s: GuidanceSettings) -> [Double] {
        var e = GuidanceEngine()
        var out: [Double] = []
        for x in samples where e.process(x, target: target, settings: s).contains(.standingStill) {
            out.append(x.time.timeIntervalSince(t0))
        }
        return out
    }
    @Test func offByDefault() {
        #expect(count((0...40).map { still(Double($0)) }, GuidanceSettings()).isEmpty)
    }
    @Test func firesOncePerStop() {
        #expect(count((0...35).map { still(Double($0)) }, on(10)) == [10])
    }
    @Test func otherInterval() {
        #expect(count((0...65).map { still(Double($0)) }, on(30)) == [30])
    }
    @Test func movingResetsTheTimer() {
        // still at `start` for 8 s, ski 30 m north, then stand still again from 10 s
        var xs = (0...8).map { still(Double($0)) }
        let moved = Coordinate(lat: start.lat + 30 / 111_195, lon: start.lon)
        xs.append(Sample(time: at(9), position: moved, speed: 3, compassHeading: 0, compassAccuracy: 5))
        xs += (10...25).map { Sample(time: at(Double($0)), position: moved, speed: 0,
                                     compassHeading: 0, compassAccuracy: 5) }
        #expect(count(xs, on(10)) == [19])
    }
    @Test func toleratesPositionJitterAndSpeedSpikes() {
        // positions wander up to ~8 m around one spot; reported speed spikes to 0.7 m/s
        let offsets: [(Double, Double)] = [(0, 0), (4, -3), (-6, 2), (7, 5), (-3, -8), (5, 1), (-7, -2), (2, 6)]
        let xs: [Sample] = (0...40).map { t in
            let (dn, de) = offsets[t % offsets.count]
            let p = Coordinate(lat: start.lat + dn / 111_195,
                               lon: start.lon + de / (111_195 * cos(start.lat * .pi / 180)))
            return Sample(time: at(Double(t)), position: p, horizontalAccuracy: 8,
                          speed: t % 3 == 0 ? 0.7 : 0.3, compassHeading: 0, compassAccuracy: 5)
        }
        #expect(count(xs, on(10)) == [10])
    }
    @Test func skiingNeverCountsAsStill() {
        // 2 m/s straight line: leaves the 10 m circle every 5 s
        let xs: [Sample] = (0...60).map { t in
            Sample(time: at(Double(t)), position: Coordinate(lat: start.lat + 2 * Double(t) / 111_195, lon: start.lon),
                   speed: 2, course: 0)
        }
        #expect(count(xs, on(5)).isEmpty)
    }
    @Test func slowSteadySkiingNeverCountsAsStill() {
        // 1 m/s straight line, below stillMaxSpeed: the circle must not follow the skier (#36)
        let xs: [Sample] = (0...90).map { t in
            Sample(time: at(Double(t)), position: Coordinate(lat: start.lat + Double(t) / 111_195, lon: start.lon),
                   horizontalAccuracy: 5, speed: 1, course: 0)
        }
        #expect(count(xs, on(15)).isEmpty)
    }
    /// Cues after the standing-still signal, for 30 s of standing 40 deg off course.
    private func afterSignal(onScreen: Bool, _ sample: (Double) -> Sample) -> (sawStill: Bool, after: [Cue], engine: GuidanceEngine) {
        var s = on(5); s.deadBandDegrees = 10
        var e = GuidanceEngine()
        var after: [Cue] = []
        var sawStill = false
        for t in 0...30 {
            let cues = e.process(sample(Double(t)), target: target, settings: s, onScreen: onScreen)
            if sawStill { after += cues }
            if cues.contains(.standingStill) { sawStill = true }
        }
        return (sawStill, after, e)
    }
    @Test func breakInPocketIsQuietUntilMovingOn() {
        // Phone in a pocket: GPS jitter gives a slow course (0.6 m/s) while standing.
        var r = afterSignal(onScreen: false) {
            Sample(time: at($0), position: start, speed: 0.6, course: 40)
        }
        #expect(r.sawStill)
        #expect(r.after.isEmpty)
        // Ski off 30 m: guidance starts again.
        let moved = Coordinate(lat: start.lat + 30 / 111_195, lon: start.lon)
        var s = on(5); s.deadBandDegrees = 10
        let back = r.engine.process(Sample(time: at(31), position: moved, speed: 3, course: 40),
                                    target: target, settings: s, onScreen: false)
        #expect(back.contains { if case .turn = $0 { true } else { false } })
    }
    @Test func breakOnScreenKeepsTurnSounds() {
        // App on screen: the skier aims with the phone, so compass turn sounds keep playing.
        let r = afterSignal(onScreen: true) {
            Sample(time: at($0), position: start, speed: 0, compassHeading: 40, compassAccuracy: 5)
        }
        #expect(r.sawStill)
        #expect(r.after.contains { if case .turn = $0 { true } else { false } })
    }
    @Test func walkingNeverCountsAsStill() {
        // 1.3 m/s walk with poor GPS (20 m): the circle is wide, but walking speed is not still
        let xs: [Sample] = (0...90).map { t in
            Sample(time: at(Double(t)), position: Coordinate(lat: start.lat + 1.3 * Double(t) / 111_195, lon: start.lon),
                   horizontalAccuracy: 20, speed: 1.3, course: 0)
        }
        #expect(count(xs, on(15)).isEmpty)
    }
    @Test func unknownSpeedUsesPosition() {
        #expect(count((0...10).map { still(Double($0), speed: -1) }, on(5)) == [5])
    }
    @Test func worksWithoutCompass() {
        var e = GuidanceEngine()
        var got = false
        for t in 0...10 {
            let s = Sample(time: at(Double(t)), position: start, speed: 0)
            got = got || e.process(s, target: target, settings: on(5)).contains(.standingStill)
        }
        #expect(got)
    }
    @Test func intervalClampedToChoices() {
        var s = GuidanceSettings(); s.stillSignalSeconds = 22
        #expect(s.clamped().stillSignalSeconds == 15 || s.clamped().stillSignalSeconds == 30)
        s.stillSignalSeconds = 500
        #expect(s.clamped().stillSignalSeconds == 60)
    }
    @Test func oldSettingsFileStillLoads() throws {
        let old = #"{"deadBandDegrees":15,"arrivalRadiusMetres":25,"distanceAnnounceMetres":null,"cueStyle":"tones","cueVolume":0.5}"#
        let s = try JSONDecoder().decode(GuidanceSettings.self, from: Data(old.utf8))
        #expect(s.deadBandDegrees == 15 && s.cueVolume == 0.5)
        #expect(s.distanceAnnounceMetres == nil)
        #expect(!s.stillSignalEnabled && s.stillSignalSeconds == 15)
    }
    @Test func roundTripKeepsAnnounceOff() throws {
        var s = GuidanceSettings(); s.distanceAnnounceMetres = nil; s.stillSignalEnabled = true; s.stillSignalSeconds = 30
        let back = try JSONDecoder().decode(GuidanceSettings.self, from: JSONEncoder().encode(s))
        #expect(back == s)
    }
}

// Covers: R8.3
@Suite struct SpeechTextTests {
    @Test func turnsIncludeRoundedDegrees() {
        #expect(SpeechText.text(for: .turn(.left, .small), error: -22) == "Left 20")
        #expect(SpeechText.text(for: .turn(.right, .large), error: 78) == "Right 80")
        #expect(SpeechText.text(for: .turn(.left, .small), error: nil) == "Left")
    }
    @Test func everyCueExceptTickAndArrivalIsSpoken() {
        let spoken: [Cue] = [.turnAround, .backOnCourse, .standingStill, .directionUnreliable,
                             .signalLost, .signalRestored, .lowAccuracy, .guidanceStarted, .guidanceStopped]
        for c in spoken { #expect(SpeechText.text(for: c, error: nil) != nil) }
        #expect(SpeechText.text(for: .onCourseTick, error: nil) == nil)
        #expect(SpeechText.text(for: .arrived, error: nil) == nil)
        #expect(SpeechText.text(for: .speak("x"), error: nil) == "x")
    }
}

// Covers: R8.4
@Suite struct SpeechExampleTests {
    @Test func examplesCoverEveryPhrase() {
        let texts = SpeechText.examples().map(\.text)
        let expected = [
            "Left 20", "Left 45", "Left 80", "Right 20", "Right 45", "Right 80",
            "Turn around", "On course", "Standing still", "Direction unreliable", "GPS signal lost",
            "GPS signal back", "Low GPS accuracy", "Navigation started", "Navigation stopped",
            "800 metres", "Nearly there", "Target reached",
            "Turn left, 20 degrees, 340 metres", "Turn right, 45 degrees, 340 metres",
            "On course, 340 metres", "Turn around, 340 metres", "Direction unreliable, 340 metres",
            "No GPS signal", "No position yet",
        ]
        #expect(texts == expected)
        #expect(Set(SpeechText.examples().map(\.label)).count == texts.count)   // labels are unique
    }
}

// Covers: R11
@Suite struct LanguageTests {
    @Test func systemChoiceFollowsPhone() {
        #expect(LanguageChoice.system.resolved(preferred: ["nb-NO", "en-US"]) == .norwegian)
        #expect(LanguageChoice.system.resolved(preferred: ["nn-NO"]) == .norwegian)
        #expect(LanguageChoice.system.resolved(preferred: ["no"]) == .norwegian)
        #expect(LanguageChoice.system.resolved(preferred: ["en-NO", "nb-NO"]) == .english)
        #expect(LanguageChoice.system.resolved(preferred: ["de-DE"]) == .english)
        #expect(LanguageChoice.system.resolved(preferred: []) == .english)
        #expect(LanguageChoice.norwegian.resolved(preferred: ["en-US"]) == .norwegian)
        #expect(LanguageChoice.english.resolved(preferred: ["nb-NO"]) == .english)
    }
    @Test func norwegianPhrases() {
        let L = Language.norwegian
        #expect(SpeechText.text(for: .turn(.left, .small), error: -22, language: L) == "Venstre 20")
        #expect(SpeechText.text(for: .turn(.right, .large), error: 80, language: L) == "Høyre 80")
        #expect(SpeechText.text(for: .distanceCall(790), error: nil, language: L) == "790 meter")
        #expect(SpeechText.text(for: .targetReached, error: nil, language: L) == "Målet er nådd")
        #expect(GuidanceEngine().describe(moving(0, err: -20), target: target, language: L)
                == .speak("Drei til venstre, 20 grader, 1000 meter"))
        #expect(GuidanceEngine().describe(noFix(0), target: target, language: L) == .speak("Ingen GPS-signal"))
    }
    @Test func everyPhraseExistsInBothLanguages() {
        let en = SpeechText.examples(.english), nb = SpeechText.examples(.norwegian)
        #expect(en.count == nb.count)
        for (a, b) in zip(en, nb) {
            #expect(!b.text.isEmpty && !b.label.isEmpty)
            if a.text.rangeOfCharacter(from: .letters) != nil { #expect(a.text != b.text) }
        }
        #expect(Set(nb.map(\.label)).count == nb.count)
    }
    @Test func spokenFollowsStyle() {
        let L = Language.english
        #expect(SpeechText.spoken(.turnAround, style: .tones, error: nil, language: L) == nil)
        #expect(SpeechText.spoken(.turnAround, style: .speech, error: nil, language: L) == "Turn around")
        #expect(SpeechText.spoken(.distanceCall(200), style: .tones, error: nil, language: L) == "200 metres")
        #expect(SpeechText.spoken(.targetReached, style: .tones, error: nil, language: L) == "Target reached")
        #expect(SpeechText.spoken(.onCourseTick, style: .speech, error: nil, language: L) == nil)
    }
    @Test func distanceFormatting() {
        #expect(Language.norwegian.formatDistance(1450, kmDecimals: 1, units: .metric) == "1,4 km"
                || Language.norwegian.formatDistance(1450, kmDecimals: 1, units: .metric) == "1,5 km")
        #expect(Language.english.formatDistance(1500, kmDecimals: 1, units: .metric) == "1.5 km")
        #expect(Language.norwegian.formatDistance(340, units: .metric) == "340 m")
    }
    @Test func oldSpeechLanguageKeyMigrates() throws {
        let en = #"{"speechLanguage":"en-US"}"#, none = #"{"cueVolume":0.5}"#
        #expect(try JSONDecoder().decode(GuidanceSettings.self, from: Data(en.utf8)).language == .english)
        #expect(try JSONDecoder().decode(GuidanceSettings.self, from: Data(none.utf8)).language == .system)
        var s = GuidanceSettings(); s.language = .norwegian
        let back = try JSONDecoder().decode(GuidanceSettings.self, from: JSONEncoder().encode(s))
        #expect(back.language == .norwegian)
    }
}
