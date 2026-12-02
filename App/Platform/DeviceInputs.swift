import UIKit
import MediaPlayer
import WhiteoutCore

/// Battery level for the guidance screen. No spoken warnings.
final class BatteryMonitor {
    var level: Double { Double(UIDevice.current.batteryLevel) }

    func start() { UIDevice.current.isBatteryMonitoringEnabled = true }

    func stop() { UIDevice.current.isBatteryMonitoringEnabled = false }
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
