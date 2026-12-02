import Foundation

/// A language the app can show and speak (R11).
public enum Language: String, Codable, Equatable, Sendable, CaseIterable {
    case english, norwegian

    /// Voice for AVSpeechSynthesizer.
    public var voiceCode: String { self == .english ? "en-GB" : "nb-NO" }

    /// Locale for number formatting (decimal comma in Norwegian).
    public var locale: Locale { Locale(identifier: self == .english ? "en_GB" : "nb_NO") }

    /// Picks the English or Norwegian (bokmål) text.
    public func t(_ english: String, _ norwegian: String) -> String {
        self == .english ? english : norwegian
    }

    /// "1.4 km" / "1,4 km", "340 m".
    public func formatDistance(_ metres: Double, kmDecimals: Int = 1) -> String {
        if metres >= 1000 {
            let f = NumberFormatter()
            f.locale = locale
            f.minimumFractionDigits = kmDecimals
            f.maximumFractionDigits = kmDecimals
            return "\(f.string(from: NSNumber(value: metres / 1000)) ?? "\(metres / 1000)") km"
        }
        return "\(Int(metres)) m"
    }
}

/// The Language setting: follow the phone, or force one language (R11.1).
public enum LanguageChoice: String, Codable, Equatable, Sendable, CaseIterable {
    case system, english, norwegian

    /// `preferred` is the phone's language list, e.g. `Locale.preferredLanguages`.
    public func resolved(preferred: [String] = Locale.preferredLanguages) -> Language {
        switch self {
        case .english: return .english
        case .norwegian: return .norwegian
        case .system:
            // Norwegian bokmål ("nb"), nynorsk ("nn") or plain "no" all use the Norwegian texts.
            let first = preferred.first?.lowercased() ?? "en"
            return ["nb", "nn", "no"].contains { first == $0 || first.hasPrefix($0 + "-") || first.hasPrefix($0 + "_") }
                ? .norwegian : .english
        }
    }
}
