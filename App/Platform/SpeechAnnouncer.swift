import AVFoundation

@MainActor
final class SpeechAnnouncer {
    private let synth = AVSpeechSynthesizer()

    var isSpeaking: Bool { synth.isSpeaking }

    /// `language` nil = system language, with English as fallback (R8.2).
    func say(_ text: String, language: String?) {
        let u = AVSpeechUtterance(string: text)
        let code = language ?? Locale.preferredLanguages.first ?? "en-US"
        u.voice = AVSpeechSynthesisVoice(language: code) ?? AVSpeechSynthesisVoice(language: "en-US")
        u.rate = AVSpeechUtteranceDefaultSpeechRate
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }
}
