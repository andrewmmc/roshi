import Foundation
import NaturalLanguage

public enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case en
    case zhTW = "zh-TW"

    /// Locale identifier used by system formatters and the `.lproj` bundle name.
    public var localeIdentifier: String {
        switch self {
        case .en: "en"
        case .zhTW: "zh-Hant"
        }
    }

    public var displayName: String {
        switch self {
        case .en: "English"
        case .zhTW: "繁體中文"
        }
    }

    /// Prefixes matched against preferred system languages, most specific first.
    static let detectionPrefixes: [(prefix: String, language: AppLanguage)] = [
        ("zh-hant", .zhTW),
        ("zh-tw", .zhTW),
        ("zh-hk", .zhTW),
        ("zh-mo", .zhTW),
        ("en", .en),
    ]

    public static func detect(preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        for language in preferredLanguages {
            let normalized = language.lowercased().replacingOccurrences(of: "_", with: "-")
            if let match = detectionPrefixes.first(where: {
                normalized == $0.prefix || normalized.hasPrefix($0.prefix + "-")
            }) {
                return match.language
            }
        }
        return .en
    }
}

/// Localized UI strings. Keys are the dotted message keys from the web catalogs,
/// e.g. `request.reasonThinkingSampling`. Missing keys fall back to English, then to the key itself.
public enum L10n {
    nonisolated(unsafe) private static var currentLanguage: AppLanguage = AppLanguage.detect()
    private static let lock = NSLock()

    public static var language: AppLanguage {
        get { lock.withLock { currentLanguage } }
        set { lock.withLock { currentLanguage = newValue } }
    }

    public static func string(_ key: String, _ args: [String: String] = [:]) -> String {
        string(key, language: language, args)
    }

    /// Looks up a string in a specific language without changing the process language.
    public static func string(_ key: String, language: AppLanguage, _ args: [String: String] = [:]) -> String {
        var message = lookup(key, language: language) ?? lookup(key, language: .en) ?? key
        for (name, value) in args {
            message = message.replacingOccurrences(of: "{\(name)}", with: value)
        }
        return message
    }

    public static func formatNumber(_ value: Double, language: AppLanguage = L10n.language) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    public static func formatDateTime(_ date: Date, language: AppLanguage = L10n.language) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language.localeIdentifier)
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    public static func countWords(_ value: String, language: AppLanguage = L10n.language) -> Int {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = value
        tokenizer.setLanguage(language == .zhTW ? .traditionalChinese : .english)
        var count = 0
        tokenizer.enumerateTokens(in: value.startIndex..<value.endIndex) { _, _ in
            count += 1
            return true
        }
        return count
    }

    static func lookup(_ key: String, language: AppLanguage) -> String? {
        if let bundle = languageBundle(language) {
            let value = bundle.localizedString(forKey: key, value: missingSentinel, table: "Localizable")
            if value != missingSentinel { return value }
        }
        // Some toolchains copy the string catalog instead of compiling it into .lproj folders.
        return catalogStrings(language)[key]
    }

    private static let missingSentinel = "\u{0}roshi.missing"
    nonisolated(unsafe) private static var catalogCache: [AppLanguage: [String: String]] = [:]

    private static func languageBundle(_ language: AppLanguage) -> Bundle? {
        let candidates: [String]
        switch language {
        case .en: candidates = ["en"]
        case .zhTW: candidates = ["zh-Hant", "zh-hant", "zh_Hant", "zh-TW", "zh-tw"]
        }
        for name in candidates {
            if let path = Bundle.module.path(forResource: name, ofType: "lproj"), let bundle = Bundle(path: path) {
                return bundle
            }
        }
        return nil
    }

    private static func catalogStrings(_ language: AppLanguage) -> [String: String] {
        lock.lock()
        if let cached = catalogCache[language] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let loaded = loadCatalog(language)
        lock.lock()
        catalogCache[language] = loaded
        lock.unlock()
        return loaded
    }

    private static func loadCatalog(_ language: AppLanguage) -> [String: String] {
        guard let url = catalogURL(),
            let data = try? Data(contentsOf: url),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let strings = root["strings"] as? [String: Any]
        else { return [:] }

        let localizationKey = language == .zhTW ? "zh-Hant" : "en"
        var result: [String: String] = [:]
        for (key, entry) in strings {
            guard let entry = entry as? [String: Any],
                let localizations = entry["localizations"] as? [String: Any],
                let unit = localizations[localizationKey] as? [String: Any],
                let stringUnit = unit["stringUnit"] as? [String: Any],
                let value = stringUnit["value"] as? String
            else { continue }
            result[key] = value
        }
        return result
    }

    private static func catalogURL() -> URL? {
        if let url = Bundle.module.url(forResource: "Localizable", withExtension: "xcstrings") { return url }
        let roots = [Bundle.module.resourceURL, Bundle.module.bundleURL].compactMap { $0 }
        for root in roots {
            for relative in ["Localizable.xcstrings", "Contents/Resources/Localizable.xcstrings"] {
                let url = root.appendingPathComponent(relative)
                if FileManager.default.fileExists(atPath: url.path) { return url }
            }
        }
        return nil
    }
}
