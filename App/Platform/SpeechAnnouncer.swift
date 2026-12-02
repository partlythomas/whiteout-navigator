import AVFoundation

@MainActor
final class SpeechAnnouncer: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()

    /// Called when speech starts and ends, so the tone engine can restart cleanly afterwards.
    var onAudioUsed: (() -> Void)?

    override init() {
        super.init()
        synth.delegate = self
        synth.usesApplicationAudioSession = true   // share the app's .playback session
    }

    var isSpeaking: Bool { synth.isSpeaking }

    /// `language` nil = system language, with English as fallback (R8.2).
    func say(_ text: String, language: String?) {
        try? AVAudioSession.sharedInstance().setActive(true)
        let u = AVSpeechUtterance(string: text)
        let code = language ?? Locale.preferredLanguages.first ?? "en-US"
        u.voice = AVSpeechSynthesisVoice(language: code) ?? AVSpeechSynthesisVoice(language: "en-US")
        u.rate = AVSpeechUtteranceDefaultSpeechRate
        onAudioUsed?()
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in self.onAudioUsed?() }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        Task { @MainActor in self.onAudioUsed?() }
    }
}
