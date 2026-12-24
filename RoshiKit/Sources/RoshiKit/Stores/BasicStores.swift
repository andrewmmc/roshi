import Foundation
import Observation

public struct AppError: Error, Equatable, LocalizedError {
    public let code: String
    public let message: String

    public init(_ code: String, message: String? = nil) {
        self.code = code
        self.message = message ?? code
    }

    public var errorDescription: String? { message }
}

public func toErrorMessage(_ error: Error?, fallback: String) -> String {
    guard let error else { return fallback }
    let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    return message.isEmpty ? fallback : message
}

public struct Toast: Identifiable, Sendable, Hashable {
    public let id: String
    public let message: String
    public let duration: TimeInterval
}

@MainActor @Observable
public final class ToastStore {
    public static let defaultDuration: TimeInterval = 2

    public private(set) var toasts: [Toast] = []

    public init() {}

    @discardableResult
    public func show(_ message: String, duration: TimeInterval = ToastStore.defaultDuration) -> Toast {
        let toast = Toast(id: makeID(length: 8), message: message, duration: duration)
        toasts.append(toast)
        return toast
    }

    public func remove(_ id: String) {
        toasts.removeAll { $0.id == id }
    }
}

public enum ThemePreference: String, Codable, Sendable, CaseIterable {
    case system, light, dark
}

/// Theme preference, persisted in `UserDefaults` (the native equivalent of the
/// web app's localStorage key `llm-tester-theme`).
@MainActor @Observable
public final class ThemeStore {
    public static let storageKey = "llm-tester-theme"

    private let defaults: UserDefaults
    public private(set) var theme: ThemePreference

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.string(forKey: Self.storageKey).flatMap(ThemePreference.init(rawValue:))
        theme = stored == .dark ? .dark : .light
    }

    public func setTheme(_ theme: ThemePreference) {
        let theme = theme == .dark ? ThemePreference.dark : .light
        self.theme = theme
        defaults.set(theme.rawValue, forKey: Self.storageKey)
    }

    /// Flip between light and dark, resolving `system` against the current appearance.
    public func toggle(currentlyDark: Bool) {
        setTheme(currentlyDark ? .light : .dark)
    }

    /// Apply the previous app's theme when this install has not chosen one yet.
    public func adoptImportedPreference(_ raw: String?) {
        guard defaults.string(forKey: Self.storageKey) == nil, let raw else { return }
        if raw == ThemePreference.dark.rawValue {
            setTheme(.dark)
        } else if raw == ThemePreference.light.rawValue {
            setTheme(.light)
        }
    }
}

@MainActor @Observable
public final class HistoryStore {
    private let database: AppDatabase
    public private(set) var entries: [HistoryEntry] = []
    public private(set) var loaded = false

    public init(database: AppDatabase) {
        self.database = database
    }

    public func load() async throws {
        guard !loaded else { return }
        entries = try await database.all(HistoryEntry.self).sorted { $0.createdAt > $1.createdAt }
        loaded = true
    }

    @discardableResult
    public func addEntry(_ entry: HistoryEntry) async throws -> HistoryEntry {
        var entry = entry
        entry.id = makeID()
        entry.createdAt = Date()
        try await database.put(entry)
        entries.insert(entry, at: 0)
        return entry
    }

    public func deleteEntry(_ id: String) async throws {
        try await database.delete(HistoryEntry.self, id: id)
        entries.removeAll { $0.id == id }
    }

    public func clearAll() async throws {
        try await database.clear(HistoryEntry.self)
        entries = []
    }
}

@MainActor @Observable
public final class EnvironmentStore {
    public static let selectionKey = "environment-selection"

    private let database: AppDatabase
    public private(set) var environments: [Environment] = []
    public private(set) var selectedEnvironmentId: String?
    public private(set) var loaded = false

    public init(database: AppDatabase) {
        self.database = database
    }

    public var selectedEnvironment: Environment? {
        environments.first { $0.id == selectedEnvironmentId }
    }

    private static func sorted(_ environments: [Environment]) -> [Environment] {
        environments.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    private static func normalizeVariables(_ variables: [EnvironmentVariable]) -> [EnvironmentVariable] {
        variables
            .map {
                EnvironmentVariable(
                    id: $0.id.isEmpty ? makeID() : $0.id, key: $0.key.trimmingCharacters(in: .whitespacesAndNewlines),
                    value: $0.value)
            }
            .filter { !$0.key.isEmpty }
    }

    public func load() async throws {
        guard !loaded else { return }
        let stored = try await database.all(Environment.self)
        let saved = try await database.setting(Self.selectionKey)?.stringValue
        let selection = stored.contains { $0.id == saved } ? saved : nil
        if selection != saved { try await saveSelection(selection) }
        environments = Self.sorted(stored)
        selectedEnvironmentId = selection
        loaded = true
    }

    @discardableResult
    public func addEnvironment(name: String) async throws -> Environment {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AppError("ENVIRONMENT_NAME_REQUIRED") }
        let environment = Environment(name: trimmed)
        let shouldSelect = selectedEnvironmentId == nil
        try await database.put(environment)
        environments = Self.sorted(environments + [environment])
        if shouldSelect {
            selectedEnvironmentId = environment.id
            try await saveSelection(environment.id)
        }
        return environment
    }

    public func updateEnvironment(_ id: String, name: String, variables: [EnvironmentVariable]) async throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AppError("ENVIRONMENT_NAME_REQUIRED") }
        guard var environment = environments.first(where: { $0.id == id }) else { return }
        environment.name = trimmed
        environment.variables = Self.normalizeVariables(variables)
        environment.updatedAt = Date()
        try await database.put(environment)
        environments = Self.sorted(environments.map { $0.id == id ? environment : $0 })
    }

    public func deleteEnvironment(_ id: String) async throws {
        try await database.delete(Environment.self, id: id)
        environments.removeAll { $0.id == id }
        if selectedEnvironmentId == id { selectedEnvironmentId = environments.first?.id }
        try await saveSelection(selectedEnvironmentId)
    }

    public func selectEnvironment(_ id: String?) {
        let next = (id?.isEmpty ?? true) ? nil : id
        selectedEnvironmentId = next
        Task { try? await saveSelection(next) }
    }

    /// Restores a saved tab environment only when that environment still exists.
    public func restoreEnvironment(_ id: String?) {
        let next = environments.contains { $0.id == id } ? id : nil
        selectEnvironment(next)
    }

    private func saveSelection(_ id: String?) async throws {
        try await database.setSetting(Self.selectionKey, id.map(JSONValue.string) ?? .null)
    }
}
