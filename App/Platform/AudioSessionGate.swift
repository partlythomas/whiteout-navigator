import AVFoundation

/// The one place that configures and activates the shared audio session (#49).
///
/// Setting the category and activating the session are blocking calls, and iOS warns
/// ("AVAudioSession Hang Risk") when they run on the main thread. They used to run before every
/// tone and every spoken phrase. The gate sets the category once and activates only when the
/// session is not already active, so a running navigation makes no session calls per cue.
@MainActor
final class AudioSessionGate {
    static let shared = AudioSessionGate()

    private let configure: () throws -> Void
    private let setActive: (Bool) throws -> Void
    private var configured = false
    private(set) var isActive = false

    init(configure: @escaping () throws -> Void = {
            try AVAudioSession.sharedInstance().setCategory(
                .playback, mode: .default, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
         },
         setActive: @escaping (Bool) throws -> Void = { on in
            if on {
                try AVAudioSession.sharedInstance().setActive(true)
            } else {
                try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
         }) {
        self.configure = configure
        self.setActive = setActive
    }

    /// Configures the session the first time, and activates it if it is not active yet.
    func activate() {
        if !configured { configured = (try? configure()) != nil }
        if !isActive { isActive = (try? setActive(true)) != nil }
    }

    func deactivate() {
        guard isActive else { return }
        try? setActive(false)
        isActive = false
    }

    /// iOS deactivated the session itself (an interruption), so the next `activate` must call it.
    func markInactive() { isActive = false }

    /// The media services were reset: the category is gone too.
    func reset() { configured = false; isActive = false }
}
