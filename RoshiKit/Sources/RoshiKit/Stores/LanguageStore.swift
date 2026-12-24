import Foundation
import Observation

@MainActor @Observable
public final class LanguageStore {
    public static let storageKey = "roshi-language"

    private let defaults: UserDefaults
    public private(set) var language: AppLanguage

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        language = Self.detect(defaults: defaults)
        L10n.language = language
    }

    public func setLanguage(_ language: AppLanguage) {
        self.language = language
        L10n.language = language
        defaults.set(language.rawValue, forKey: Self.storageKey)
    }

    /// Apply the previous app's language when this install has not chosen one yet.
    public func adoptImportedLanguage(_ raw: String?) {
        guard defaults.string(forKey: Self.storageKey) == nil,
            let raw, let language = AppLanguage(rawValue: raw)
        else { return }
        setLanguage(language)
    }

    static func detect(defaults: UserDefaults) -> AppLanguage {
        if let stored = defaults.string(forKey: storageKey), let language = AppLanguage(rawValue: stored) {
            return language
        }
        return AppLanguage.detect()
    }
}
