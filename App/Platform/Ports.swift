import Foundation
import WhiteoutCore

/// What starting navigation found out about location permission (R10.2, R10.3, R10.4).
enum LocationAuthResult: Equatable {
    case ok
    case denied
    /// "Precise Location" is off: fixes are kilometres off, so navigation cannot work.
    case reducedAccuracy
}

// The four device services GuidanceController drives. The app uses the real classes;
// tests swap in fakes so start/stop/arrival can be checked without a phone.

@MainActor protocol LocationSource: AnyObject {
    func ensureAuthorized() async -> LocationAuthResult
    func start() -> AsyncStream<Sample>
    func stop()
}

@MainActor protocol CueAudio: AnyObject {
    var busyUntil: Date { get }
    var isMonoRoute: Bool { get }
    func activateSession()
    func deactivateSession()
    func play(_ spec: ToneSpec, volume: Double)
    func markNeedsRestart()
    /// Keeps a silent stream playing while navigating, so iOS sends headset presses here.
    func startKeepAlive()
    func stopKeepAlive()
}

@MainActor protocol Speaker: AnyObject {
    var isSpeaking: Bool { get }
    var onAudioUsed: (() -> Void)? { get set }
    func say(_ text: String, language: Language)
    func stop()
    func hasVoice(_ code: String) -> Bool
}

@MainActor protocol RemoteControls: AnyObject {
    var onAction: ((HeadsetPressDetector.Action) -> Void)? { get set }
    func start()
    func stop()
}

extension LocationAuthResult: Identifiable {
    var id: Self { self }
}
