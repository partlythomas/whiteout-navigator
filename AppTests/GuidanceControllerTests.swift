// Covers: R3.1 (start/stop), R6.3 (end after arrival), R10.3, R10.4 (permission results),
// R11.3 (speech language fallback). Device services are fakes, so no phone is needed.
import XCTest
import WhiteoutCore
@testable import WhiteoutNavigator

@MainActor
final class FakeLocation: LocationSource {
    var auth: LocationAuthResult = .ok
    var holdAuth = false
    private var authWaiters: [CheckedContinuation<Void, Never>] = []
    private(set) var startCount = 0
    private(set) var stopCount = 0
    private var cont: AsyncStream<Sample>.Continuation?

    func ensureAuthorized() async -> LocationAuthResult {
        if holdAuth { await withCheckedContinuation { authWaiters.append($0) } }
        return auth
    }
    func releaseAuth() { holdAuth = false; authWaiters.forEach { $0.resume() }; authWaiters.removeAll() }
    func start() -> AsyncStream<Sample> {
        startCount += 1
        return AsyncStream { self.cont = $0 }
    }
    func stop() { stopCount += 1; cont?.finish(); cont = nil }
    func send(_ s: Sample) { cont?.yield(s) }
}

@MainActor
final class FakeAudio: CueAudio {
    var busyUntil = Date.distantPast
    var isMonoRoute = false
    private(set) var played = 0
    func activateSession() {}
    func deactivateSession() {}
    func play(_ spec: ToneSpec, volume: Double) { played += 1 }
    func markNeedsRestart() {}
    private(set) var navigating = false
    func setNavigating(_ on: Bool) { navigating = on }
}

@MainActor
final class FakeSpeaker: Speaker {
    var isSpeaking = false
    var onAudioUsed: (() -> Void)?
    var voices: Set<String> = ["en-GB", "nb-NO"]
    private(set) var said: [(String, Language)] = []
    func say(_ text: String, language: Language) { said.append((text, language)) }
    func stop() {}
    func hasVoice(_ code: String) -> Bool { voices.contains(code) }
}

@MainActor
final class GuidanceControllerTests: XCTestCase {
    private let target = Coordinate(lat: 60.009, lon: 8)
    private var loc: FakeLocation!, audio: FakeAudio!, speech: FakeSpeaker!

    private func make() -> GuidanceController {
        loc = FakeLocation(); audio = FakeAudio(); speech = FakeSpeaker()
        let c = GuidanceController(location: loc, audio: audio, speech: speech)
        c.arrivalStopDelay = 0.3
        return c
    }

    /// Two accurate fixes 11 m from the target: arrival.
    private func arrive() {
        let p = Coordinate(lat: 60.009 - 11 / 111_195, lon: 8)
        loc.send(Sample(time: Date(), position: p, speed: 2, course: 0))
        loc.send(Sample(time: Date().addingTimeInterval(1), position: p, speed: 2, course: 0))
    }

    private func settle(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }

    func testDoubleStartDuringPermissionPromptRunsOnce() async {
        let c = make()
        loc.holdAuth = true
        async let first = c.start(target: target, settings: GuidanceSettings())
        await settle(0.05)
        let second = await c.start(target: target, settings: GuidanceSettings())   // tapped again
        loc.releaseAuth()
        _ = await first
        XCTAssertEqual(second, .ok)
        XCTAssertTrue(c.isActive)
        XCTAssertEqual(loc.startCount, 1)
        c.stop()
    }

    func testDeniedAndReducedAccuracyDoNotStart() async {
        let c = make()
        loc.auth = .denied
        let a = await c.start(target: target, settings: GuidanceSettings())
        XCTAssertEqual(a, .denied)
        loc.auth = .reducedAccuracy
        let b = await c.start(target: target, settings: GuidanceSettings())
        XCTAssertEqual(b, .reducedAccuracy)
        XCTAssertFalse(c.isActive)
        XCTAssertEqual(loc.startCount, 0)
    }

    func testArrivalEndsNavigationAfterTheDelay() async {
        let c = make()
        _ = await c.start(target: target, settings: GuidanceSettings())
        arrive()
        await settle(0.1)
        XCTAssertTrue(c.isActive, "still active during the arrival delay")
        await settle(0.5)
        XCTAssertFalse(c.isActive)
        XCTAssertEqual(loc.stopCount, 1)
    }

    func testStopDuringArrivalDelayThenRestartIsNotStoppedByTheOldTimer() async {
        let c = make()
        _ = await c.start(target: target, settings: GuidanceSettings())
        arrive()
        await settle(0.1)
        c.stop()                                              // user stops during the delay
        let r = await c.start(target: target, settings: GuidanceSettings())   // and starts again
        XCTAssertEqual(r, .ok)
        await settle(0.6)                                     // past the old timer
        XCTAssertTrue(c.isActive, "the cancelled arrival timer must not stop the new run")
        c.stop()
    }

    func testRestartAfterArrival() async {
        let c = make()
        _ = await c.start(target: target, settings: GuidanceSettings())
        arrive()
        await settle(0.6)
        XCTAssertFalse(c.isActive)
        _ = await c.start(target: target, settings: GuidanceSettings())
        XCTAssertTrue(c.isActive)
        XCTAssertEqual(loc.startCount, 2)
        c.stop()
    }

    func testSpeechFallsBackToEnglishWithoutNorwegianVoice() {
        let c = make()
        var s = GuidanceSettings(); s.language = .norwegian
        c.updateSettings(s)
        XCTAssertEqual(c.language, .norwegian)
        speech.voices = ["en-GB"]
        XCTAssertEqual(c.language, .english)
        c.sayDirection()                                      // no position yet
        XCTAssertEqual(speech.said.last?.0, "No position yet")
        XCTAssertEqual(speech.said.last?.1, .english)
    }

    // Issue #4: R3.2, R3.5, R8.3

    func testStartPlaysTheStartedCue() async {
        let c = make()
        _ = await c.start(target: target, settings: GuidanceSettings())
        await settle(0.4)                                     // one pump tick
        XCTAssertEqual(audio.played, 1, "the 'navigation started' tone plays once")
        c.stop()
    }

    func testStartedCueIsSpokenInSpeechStyle() async {
        let c = make()
        var s = GuidanceSettings(); s.cueStyle = .speech; s.language = .english
        _ = await c.start(target: target, settings: s)
        await settle(0.4)
        XCTAssertEqual(speech.said.first?.0, "Navigation started")
        c.stop()
    }

    func testStopPlaysTheStoppedCueAndStopsLocation() async {
        let c = make()
        _ = await c.start(target: target, settings: GuidanceSettings())
        await settle(0.4)
        let before = audio.played
        c.stop()
        XCTAssertEqual(audio.played, before + 1, "the 'navigation stopped' tone plays")
        XCTAssertEqual(loc.stopCount, 1)
        XCTAssertFalse(c.isActive)
    }

    func testAudioEngineKeepsRunningWhileNavigating() async {
        // #35: the engine must not be stopped between cues during navigation.
        let c = make()
        XCTAssertFalse(audio.navigating)
        _ = await c.start(target: target, settings: GuidanceSettings())
        XCTAssertTrue(audio.navigating)
        c.stop()
        XCTAssertFalse(audio.navigating)
    }

    func testSpokenTurnsAreAtLeastThreeSecondsApart() {
        let c = make()
        var s = GuidanceSettings(); s.cueStyle = .speech; s.language = .english
        c.updateSettings(s)
        c.play(.turn(.left, .small))
        c.play(.turn(.left, .medium))                         // 0 s later: dropped
        c.play(.turn(.right, .large))                         // still inside 3 s: dropped
        XCTAssertEqual(speech.said.count, 1)
        c.play(.turnAround)                                   // other cues are not limited
        XCTAssertEqual(speech.said.map(\.0), ["Left", "Turn around"])
    }
}
