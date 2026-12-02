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

    let location: LocationService
    let audio = AudioCueEngine()
    let speech = SpeechAnnouncer()

    private var engine = GuidanceEngine()
    private var scheduler = CueScheduler()
    private var target: Coordinate?
    private var settings = GuidanceSettings()
    private var lastSample: Sample?
    private var tasks: [Task<Void, Never>] = []
    private let headset = HeadsetControls()
    private var finishing = false

    init(location: LocationService) {
        self.location = location
        speech.onAudioUsed = { [audio] in audio.markNeedsRestart() }
    }

    // MARK: start / stop

    /// Returns false when location permission is denied (R10.3).
    /// `simulated` feeds a fixed track instead of GPS (debug mode).
    func start(target: Coordinate, settings: GuidanceSettings, simulated: [Sample]? = nil) async -> Bool {
        guard !isActive else { return true }
        if simulated == nil {
            guard await location.ensureAuthorized() else { return false }
        }
        self.target = target
        self.settings = settings.clamped()
        engine = GuidanceEngine()
        scheduler = CueScheduler()
        finishing = false
        lastSample = nil
        display = Display()
        isActive = true

        audio.activateSession()
        headset.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .sayDirection: self.sayDirection()
            case .stop: self.stop()
            }
        }
        headset.start()
        submit(.guidanceStarted)

        if let sim = simulated {
            tasks.append(Task { [weak self] in
                for s in sim {
                    guard !Task.isCancelled, let self else { return }
                    var s = s; s.time = Date()
                    self.handle(s)
                    try? await Task.sleep(nanoseconds: 200_000_000)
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
        return true
    }

    func stop(announce: Bool = true) {
        guard isActive else { return }
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        location.stop()
        headset.stop()
        isActive = false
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
            tasks.append(Task { [weak self] in
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                self?.stop(announce: false)
            })
        }
    }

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

    /// Language for speech, resolved from the setting (R11).
    var language: Language { settings.language.resolved() }

    private var lastSpokenTurn = Date.distantPast

    func updateSettings(_ s: GuidanceSettings) { settings = s.clamped() }

    // MARK: debug simulation

    /// About 1.2 km track toward `target`, starting 25 degrees off, corrected after 40 s.
    static func demoTrack(to target: Coordinate) -> [Sample] {
        var pos = Coordinate(lat: target.lat - 1200 / 111_195, lon: target.lon)
        var out: [Sample] = []
        for i in 0..<600 {
            let course = i < 40 ? 25.0 : Geo.bearing(from: pos, to: target)
            let r = course * .pi / 180
            pos = Coordinate(lat: pos.lat + 4 * cos(r) / 111_195,
                             lon: pos.lon + 4 * sin(r) / (111_195 * cos(pos.lat * .pi / 180)))
            out.append(Sample(time: Date(), position: pos, speed: 4, course: course))
            if Geo.distance(pos, target) < 20 { break }
        }
        return out
    }
}
