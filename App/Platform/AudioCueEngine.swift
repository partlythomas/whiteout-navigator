import AVFoundation
import WhiteoutCore

/// Plays rendered tone cues with stereo pan (design section 7).
@MainActor
final class AudioCueEngine: CueAudio {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: ToneSynth.sampleRate, channels: 1)!
    private var configured = false
    private var idleTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []

    /// A new cue should not start before this time.
    private(set) var busyUntil = Date.distantPast

    init() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                                        queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            Task { @MainActor in self?.restartAfterInterruption() }
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                        queue: .main) { [weak self] _ in
            Task { @MainActor in self?.markNeedsRestart() }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil,
                                        queue: .main) { [weak self] _ in
            Task { @MainActor in self?.markNeedsRestart() }
        })
    }

    /// True when the output route is mono (Bluetooth hands-free), so pan cannot carry direction (R4.9).
    var isMonoRoute: Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { $0.portType == .bluetoothHFP }
    }

    func activateSession() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? s.setActive(true)
    }

    func deactivateSession() {
        idleTask?.cancel()
        player.stop(); engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func startIfNeeded() throws {
        if !configured {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            engine.attach(silence)
            engine.connect(silence, to: engine.mainMixerNode, format: format)
            configured = true
        }
        // After speech or an audio configuration change the engine can report "running"
        // while its output is dead. Restart it cleanly before the next tone.
        if needsRestart {
            needsRestart = false
            player.stop()
            engine.stop()
        }
        if !engine.isRunning {
            activateSession()
            try engine.start()
            if keepAliveOn { playSilence() }
        }
    }

    // MARK: keep-alive (headset controls, R3.5 / R5.3)
    //
    // iOS sends headset presses to the app that is playing audio. Cues are short and sparse,
    // so while navigating a silent buffer loops on its own node to keep this app "playing".
    // Costs a little battery; only runs during navigation. Needs a device check (task 37).

    private let silence = AVAudioPlayerNode()
    private var keepAliveOn = false

    func startKeepAlive() {
        keepAliveOn = true
        idleTask?.cancel()
        try? startIfNeeded()
        playSilence()
    }

    func stopKeepAlive() {
        keepAliveOn = false
        silence.stop()
    }

    private func playSilence() {
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(ToneSynth.sampleRate)) else { return }
        buf.frameLength = buf.frameCapacity          // one second of zeros
        silence.stop()
        silence.scheduleBuffer(buf, at: nil, options: .loops)
        silence.play()
    }

    /// Call when something else (speech) has used the audio session.
    func markNeedsRestart() { needsRestart = true }
    private var needsRestart = false

    private func restartAfterInterruption() {
        guard configured else { return }
        activateSession()
        try? engine.start()
    }

    func play(_ spec: ToneSpec, volume: Double) {
        let samples = ToneSynth.render(spec)
        guard !samples.isEmpty,
              let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))
        else { return }
        buf.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { src in
            buf.floatChannelData![0].update(from: src.baseAddress!, count: samples.count)
        }
        do { try startIfNeeded() } catch {
            // one retry (design section 12)
            try? engine.start()
            guard engine.isRunning else { return }
        }
        player.pan = spec.pan
        player.volume = Float(min(1, max(0, volume)))
        player.scheduleBuffer(buf, at: nil, options: .interrupts)
        player.play()
        let ms = ToneSynth.totalMillis(spec)
        busyUntil = Date().addingTimeInterval(Double(ms) / 1000 + 0.1)

        // Stop the engine when idle for more than 5 s to save battery (R9),
        // unless the keep-alive is running during navigation.
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000 + 5_000_000_000)
            guard !Task.isCancelled, let self, !self.keepAliveOn else { return }
            self.engine.stop()
        }
    }
}
