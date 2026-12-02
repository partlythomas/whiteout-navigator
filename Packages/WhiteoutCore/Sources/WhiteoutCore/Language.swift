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

    /// Short distances in metres (feet), longer ones in km (miles) with two decimals:
    /// "340 m", "1.45 km" / "1,45 km", "820 ft", "1.20 mi". Units follow the phone by default.
    public func formatDistance(_ metres: Double, kmDecimals: Int = 2, units: UnitSystem = .system) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.minimumFractionDigits = kmDecimals
        f.maximumFractionDigits = kmDecimals
        func num(_ v: Double) -> String { f.string(from: NSNumber(value: v)) ?? "\(v)" }
        switch units {
        case .metric:
            return metres >= 1000 ? "\(num(metres / 1000)) km" : "\(Int(metres.rounded())) m"
        case .imperial:
            let feet = metres * 3.280839895
            return feet >= 528 ? "\(num(metres / 1609.344)) mi" : "\(Int(feet.rounded())) ft"
        }
    }
}

/// Kilometres or miles. `.system` follows the phone's region setting.
public enum UnitSystem: Equatable, Sendable {
    case metric, imperial

    public static var system: UnitSystem {
        Locale.current.measurementSystem == .metric ? .metric : .imperial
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
