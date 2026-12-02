import UIKit
import MediaPlayer
import WhiteoutCore

/// Spoken battery warnings at 20% and 10% (R7.4).
final class BatteryMonitor {
    var onCue: ((Cue) -> Void)?
    private var warner = BatteryWarner()
    private var observer: NSObjectProtocol?

    var level: Double { Double(UIDevice.current.batteryLevel) }

    func start() {
        warner = BatteryWarner()
        UIDevice.current.isBatteryMonitoringEnabled = true
        observer = NotificationCenter.default.addObserver(
            forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.check()
        }
        check()
    }

    func stop() {
        if let o = observer { NotificationCenter.default.removeObserver(o) }
        observer = nil
        UIDevice.current.isBatteryMonitoringEnabled = false
    }

    private func check() {
        if let cue = warner.update(level: level) { onCue?(cue) }
    }
}

/// Headset button: one press says the direction, two quick presses stop guidance (R3.5, R5.3).
final class HeadsetControls {
    var onAction: ((HeadsetPressDetector.Action) -> Void)?
    private var detector = HeadsetPressDetector()
    private var targets: [(MPRemoteCommand, Any)] = []

    func start() {
        detector = HeadsetPressDetector()
        let c = MPRemoteCommandCenter.shared()
        for cmd in [c.togglePlayPauseCommand, c.playCommand, c.pauseCommand] {
            cmd.isEnabled = true
            let t = cmd.addTarget { [weak self] _ in
                guard let self else { return .commandFailed }
                let action = self.detector.press(at: Date())
                DispatchQueue.main.async { self.onAction?(action) }
                return .success
            }
            targets.append((cmd, t))
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "Whiteout Navigator guidance"
        ]
    }

    func stop() {
        for (cmd, t) in targets { cmd.removeTarget(t) }
        targets.removeAll()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}
