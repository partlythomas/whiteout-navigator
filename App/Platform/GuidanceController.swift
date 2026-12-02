import Foundation
import Combine
import WhiteoutCore

/// Connects location -> engine -> scheduler -> audio/speech (design section 1).
@MainActor
final class GuidanceController: ObservableObject {
    struct Display: Equatable {
        var distance: Double?
        var bearing: Double?
        var error: Double?
        var accuracy: Double?
        var noFix = false
    }

    @Published private(set) var isActive = false
    @Published private(set) var display = Display()
    /// Current part of the scripted trip while simulating, else nil.
    @Published private(set) var simPhase: SimulationScenario.Phase?

    let location: LocationSource
    let audio: CueAudio
    let speech: Speaker

    private var engine = GuidanceEngine()
    private var scheduler = CueScheduler()
    private var target: Coordinate?
    private var settings = GuidanceSettings()
    private var lastSample: Sample?
    private var tasks: [Task<Void, Never>] = []
    private let headset: RemoteControls
    private var finishing = false
    private var starting = false

    /// The app passes the real device services; tests pass fakes.
    init(location: LocationSource, audio: CueAudio? = nil, speech: Speaker? = nil,
         headset: RemoteControls? = nil) {
        self.location = location
        self.audio = audio ?? AudioCueEngine()
        self.speech = speech ?? SpeechAnnouncer()
        self.headset = headset ?? HeadsetControls()
        self.speech.onAudioUsed = { [audio = self.audio] in audio.markNeedsRestart() }
    }

    // MARK: start / stop

    /// Returns `.denied` or `.reducedAccuracy` when location cannot work (R10.3, R10.4).
    /// `scenario` feeds a scripted trip instead of GPS (debug mode), played at 2x speed.
    @discardableResult
    func start(target: Coordinate, settings: GuidanceSettings,
               scenario: [SimulationScenario.Step]? = nil) async -> LocationAuthResult {
        // `starting` covers the permission prompt, which can take a while: a second tap on
        // Start must not launch a second run (duplicate loops, headset presses counted twice).
        guard !isActive, !starting else { return .ok }
        starting = true
        defer { starting = false }
        if scenario == nil {
            let auth = await location.ensureAuthorized()
            guard auth == .ok else { return auth }
        }
        guard !isActive else { return .ok }
        self.target = target
        self.settings = settings.clamped()
        engine = GuidanceEngine()
        scheduler = CueScheduler()
        finishing = false
        lastSample = nil
        display = Display()
        isActive = true

        audio.activateSession()
        audio.startKeepAlive()
        headset.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .sayDirection: self.sayDirection()
            case .stop: self.stop()
            }
        }
        headset.start()
        submit(.guidanceStarted)

        if let steps = scenario {
            let t0 = Date()
            tasks.append(Task { [weak self] in
                for step in steps {
                    guard !Task.isCancelled, let self else { return }
                    // Sample times stay in simulated seconds so the engine's timers behave as on a trip.
                    var s = step.sample
                    s.time = t0.addingTimeInterval(s.time.timeIntervalSince(steps[0].sample.time))
                    self.simPhase = step.phase
                    self.handle(s)
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            })
        } else {
            let stream = location.start()
            tasks.append(Task { [weak self] in
                for await s in stream {
                    guard !Task.isCancelled, let self else { return }
                    self.handle(s)
                }
            })
        }
        tasks.append(Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                self?.pump()
            }
        })
        return .ok
    }

    func stop(announce: Bool = true) {
        guard isActive else { return }
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        location.stop()
        headset.stop()
        audio.stopKeepAlive()
        isActive = false
        simPhase = nil
        speech.stop()
        if announce { play(.guidanceStopped) }
        Task { [audio] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if !self.isActive { audio.deactivateSession() }
        }
    }

    func sayDirection() {
        guard let t = target, let s = lastSample else {
            speech.say(SpeechText.noPosition(language), language: language); return
        }
        if case .speak(let text) = engine.describe(s, target: t, language: language) {
            speech.say(text, language: language)
        }
    }

    // MARK: samples and cues

    private func handle(_ s: Sample) {
        guard isActive, let t = target else { return }
        lastSample = s
        var d = display
        d.accuracy = s.position == nil ? nil : s.horizontalAccuracy
        if let p = s.position {
            d.distance = Geo.distance(p, t)
            d.bearing = Geo.bearing(from: p, to: t)
            if let h = GuidanceEngine.heading(for: s) {
                d.error = Geo.courseError(heading: h, bearing: d.bearing!)
            } else { d.error = nil }
            d.noFix = false
        } else {
            d.noFix = true
        }
        display = d

        for c in engine.process(s, target: t, settings: settings) { submit(c) }

        if engine.arrived, !finishing {
            finishing = true
            let delay = arrivalStopDelay
            tasks.append(Task { [weak self] in
                // Only stop if the wait really finished: a cancelled task (the user already
                // stopped, maybe restarted) must not stop a later run.
                guard (try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))) != nil,
                      !Task.isCancelled else { return }
                self?.stop(announce: false)
            })
        }
    }

    /// Seconds between "Target reached" and the automatic end of navigation (R6.3).
    var arrivalStopDelay: TimeInterval = 6

    private func submit(_ cue: Cue) { scheduler.submit(cue, at: Date()) }

    private func pump() {
        guard isActive, Date() >= audio.busyUntil else { return }
        if let cue = scheduler.next(at: Date(), speechPlaying: speech.isSpeaking) { play(cue) }
    }

    /// Always the tone, whatever the cue style (Test sounds).
    func playTone(_ cue: Cue) {
        if let spec = ToneSynth.spec(for: cue, mono: audio.isMonoRoute) {
            audio.play(spec, volume: settings.cueVolume)
        }
    }

    /// Plays one cue now, as speech or tone per the cue style.
    /// `error` overrides the live course error (Test sounds uses example values).
    func play(_ cue: Cue, error: Double? = nil) {
        if let text = SpeechText.spoken(cue, style: settings.cueStyle,
                                        error: error ?? display.error, language: language) {
            if case .turn = cue, error == nil {
                guard Date().timeIntervalSince(lastSpokenTurn) >= SpeechText.minTurnGapSeconds else { return }
                lastSpokenTurn = Date()
            }
            speech.say(text, language: language)
            return
        }
        if let spec = ToneSynth.spec(for: cue, mono: audio.isMonoRoute) {
            audio.play(spec, volume: settings.cueVolume)
        }
    }

    /// Language for speech (R11.3): the chosen language, or English when the phone has no voice
    /// for it, so an English voice never reads Norwegian words.
    var language: Language {
        SpeechText.speechLanguage(for: settings.language.resolved(), hasVoice: speech.hasVoice)
    }

    private var lastSpokenTurn = Date.distantPast

    func updateSettings(_ s: GuidanceSettings) { settings = s.clamped() }
}
