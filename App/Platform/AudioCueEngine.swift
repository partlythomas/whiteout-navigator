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
    private var navigating = false

    /// A new cue should not start before this time.
    private(set) var busyUntil = Date.distantPast

    init() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                                        queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor in
                // iOS deactivated the session; the gate must activate it again.
                AudioSessionGate.shared.markInactive()
                if type == .ended { self?.restartAfterInterruption() }
            }
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                        queue: .main) { [weak self] _ in
            Task { @MainActor in self?.markNeedsRestart() }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil,
                                        queue: .main) { [weak self] _ in
            Task { @MainActor in AudioSessionGate.shared.reset(); self?.markNeedsRestart() }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil,
                                        queue: .main) { [weak self] _ in
            Task { @MainActor in self?.markNeedsRestart() }
        })
    }

    /// True when the output is mono, so pan cannot carry direction (R4.9): any Bluetooth
    /// hands-free route, or outputs that report a single channel (one AirPod, a mono speaker).
    var isMonoRoute: Bool {
        let outs = AVAudioSession.sharedInstance().currentRoute.outputs.map {
            AudioOutput(isHandsFree: $0.portType == .bluetoothHFP, channelCount: $0.channels?.count)
        }
        return AudioOutput.isMono(outs)
    }

    func activateSession() { AudioSessionGate.shared.activate() }

    /// While navigating, the engine keeps running between cues. A stopped engine may not be
    /// restarted while the app is in the background with a mixable session, so the next cue
    /// was silently lost with the phone in a pocket (#35). Costs some battery (R9).
    func setNavigating(_ on: Bool) {
        navigating = on
        if on { idleTask?.cancel() }
    }

    func deactivateSession() {
        idleTask?.cancel()
        player.stop(); engine.stop()
        AudioSessionGate.shared.deactivate()
    }

    private func startIfNeeded() throws {
        if !configured {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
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
        }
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

        // Outside navigation (Test sounds), stop the engine when idle for more than 5 s
        // to save battery (R9). During navigation it keeps running, see setNavigating.
        idleTask?.cancel()
        guard !navigating else { return }
        idleTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000 + 5_000_000_000)
            guard !Task.isCancelled, let self, !self.navigating else { return }
            self.engine.stop()
        }
    }
}
