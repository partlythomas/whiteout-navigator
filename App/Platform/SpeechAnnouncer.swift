import AVFoundation
import WhiteoutCore

@MainActor
final class SpeechAnnouncer: NSObject, AVSpeechSynthesizerDelegate, Speaker {
    private let synth = AVSpeechSynthesizer()

    /// Called when speech starts and ends, so the tone engine can restart cleanly afterwards.
    var onAudioUsed: (() -> Void)?

    override init() {
        super.init()
        synth.delegate = self
        synth.usesApplicationAudioSession = true   // share the app's .playback session
    }

    var isSpeaking: Bool { synth.isSpeaking }

    /// Speaks `text` with a voice for `language`, falling back to English (R11.2).
    func say(_ text: String, language: Language) {
        AudioSessionGate.shared.activate()   // no session call when it is already active (#49)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: language.voiceCode)
            ?? AVSpeechSynthesisVoice(language: "en-GB")
        u.rate = AVSpeechUtteranceDefaultSpeechRate
        onAudioUsed?()
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }

    /// True when the phone has a voice for this language (e.g. "nb-NO").
    func hasVoice(_ code: String) -> Bool { AVSpeechSynthesisVoice(language: code) != nil }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in self.onAudioUsed?() }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        Task { @MainActor in self.onAudioUsed?() }
    }
}
