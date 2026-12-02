import UIKit
import MediaPlayer
import WhiteoutCore

/// Headset button: one press says the direction, two quick presses stop navigation (R3.5, R5.3).
/// Works together with AudioCueEngine's keep-alive: iOS only routes presses to the app that plays.
final class HeadsetControls: RemoteControls {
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
            MPMediaItemPropertyTitle: "Whiteout Navigator",
            MPNowPlayingInfoPropertyPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyIsLiveStream: true,
        ]
    }

    func stop() {
        for (cmd, t) in targets { cmd.removeTarget(t) }
        targets.removeAll()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}
