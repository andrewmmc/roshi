import Foundation

/// A record persisted in its own table, keyed by `id`.
public protocol DatabaseRecord: Codable, Sendable, Identifiable where ID == String {
    static var tableName: String { get }
}

extension ProviderConfig: DatabaseRecord { public static var tableName: String { "providers" } }
extension HistoryEntry: DatabaseRecord { public static var tableName: String { "history" } }
extension Collection: DatabaseRecord { public static var tableName: String { "collections" } }
extension SavedRequest: DatabaseRecord { public static var tableName: String { "savedRequests" } }
extension Environment: DatabaseRecord { public static var tableName: String { "environments" } }
extension EvalRunRecord: DatabaseRecord { public static var tableName: String { "evalRuns" } }
extension EvalCollection: DatabaseRecord { public static var tableName: String { "evalCollections" } }

public enum DatabaseError: Error, LocalizedError {
    case corruptTable(String, underlying: Error)
    case writeFailed(String, underlying: Error)

    public var errorDescription: String? {
        switch self {
        case .corruptTable(let table, let error): "Could not read \(table): \(error.localizedDescription)"
        case .writeFailed(let table, let error): "Could not save \(table): \(error.localizedDescription)"
        }
    }
}

/// Local persistence replacing the web app's IndexedDB (Dexie) database.
///
/// Each table is a JSON array file under `directory`; settings are a single
/// JSON object file. Tables are loaded lazily and kept in memory. Passing a nil
/// directory keeps everything in memory (used by tests and previews).
public actor AppDatabase {
    public static let defaultDirectory: URL = {
        let base =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("Roshi", isDirectory: true)
    }()

    public let directory: URL?
    private var tables: [String: [String: Data]] = [:]
    private var tableOrder: [String: [String]] = [:]
    private var settings: [String: JSONValue]?

    public init(directory: URL?) {
        self.directory = directory
    }

    public static func inMemory() -> AppDatabase { AppDatabase(directory: nil) }

    // MARK: Records

    public func all<T: DatabaseRecord>(_ type: T.Type) throws -> [T] {
        try loadTable(T.tableName)
        let decoder = RoshiJSON.makeDecoder()
        let rows = tables[T.tableName] ?? [:]
        return try (tableOrder[T.tableName] ?? []).compactMap { id in
            guard let data = rows[id] else { return nil }
            do {
                return try decoder.decode(T.self, from: data)
            } catch {
                throw DatabaseError.corruptTable(T.tableName, underlying: error)
            }
        }
    }

    public func get<T: DatabaseRecord>(_ type: T.Type, id: String) throws -> T? {
        try loadTable(T.tableName)
        guard let data = tables[T.tableName]?[id] else { return nil }
        return try RoshiJSON.decode(T.self, from: data)
    }

    public func put<T: DatabaseRecord>(_ record: T) throws {
        try bulkPut([record])
    }

    public func bulkPut<T: DatabaseRecord>(_ records: [T]) throws {
        guard !records.isEmpty else { return }
        try loadTable(T.tableName)
        let encoder = RoshiJSON.makeEncoder()
        for record in records {
            let data = try encoder.encode(record)
            if tables[T.tableName]?.updateValue(data, forKey: record.id) == nil {
                tableOrder[T.tableName, default: []].append(record.id)
            }
        }
        try saveTable(T.tableName)
    }

    public func delete<T: DatabaseRecord>(_ type: T.Type, id: String) throws {
        try bulkDelete(type, ids: [id])
    }

    public func bulkDelete<T: DatabaseRecord>(_ type: T.Type, ids: [String]) throws {
        try loadTable(T.tableName)
        let idSet = Set(ids)
        var changed = false
        for id in idSet where tables[T.tableName]?.removeValue(forKey: id) != nil { changed = true }
        guard changed else { return }
        tableOrder[T.tableName]?.removeAll { idSet.contains($0) }
        try saveTable(T.tableName)
    }

    public func clear<T: DatabaseRecord>(_ type: T.Type) throws {
        tables[T.tableName] = [:]
        tableOrder[T.tableName] = []
        try saveTable(T.tableName)
    }

    /// Replace the whole table contents in one write.
    public func replaceAll<T: DatabaseRecord>(_ records: [T]) throws {
        tables[T.tableName] = [:]
        tableOrder[T.tableName] = []
        let encoder = RoshiJSON.makeEncoder()
        for record in records {
            if tables[T.tableName]?.updateValue(try encoder.encode(record), forKey: record.id) == nil {
                tableOrder[T.tableName, default: []].append(record.id)
            }
        }
        try saveTable(T.tableName)
    }

    // MARK: Settings

    public func setting(_ key: String) throws -> JSONValue? {
        try loadSettings()
        return settings?[key]
    }

    public func setting<T: Decodable>(_ key: String, as type: T.Type) throws -> T? {
        guard let value = try setting(key), !value.isNull else { return nil }
        return try RoshiJSON.fromJSONValue(type, value)
    }

    public func setSetting(_ key: String, _ value: JSONValue?) throws {
        try loadSettings()
        settings?[key] = value
        try saveSettings()
    }

    public func setSetting<T: Encodable>(_ key: String, encoding value: T) throws {
        try setSetting(key, RoshiJSON.toJSONValue(value))
    }

    // MARK: Reset

    /// Delete every table and setting (the native equivalent of `db.delete()`).
    public func deleteEverything() throws {
        tables = [:]
        tableOrder = [:]
        settings = [:]
        guard let directory else { return }
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
    }

    // MARK: Files

    private func fileURL(_ name: String) -> URL? {
        directory?.appendingPathComponent("\(name).json")
    }

    private func loadTable(_ name: String) throws {
        guard tables[name] == nil else { return }
        tables[name] = [:]
        tableOrder[name] = []
        guard let url = fileURL(name), FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let value = try JSONValue.parse(data: Data(contentsOf: url))
            for row in value.arrayValue ?? [] {
                guard let id = row["id"]?.stringValue else { continue }
                if tables[name]?.updateValue(Data(row.serialized().utf8), forKey: id) == nil {
                    tableOrder[name, default: []].append(id)
                }
            }
        } catch {
            tables[name] = nil
            tableOrder[name] = nil
            throw DatabaseError.corruptTable(name, underlying: error)
        }
    }

    private func saveTable(_ name: String) throws {
        guard let url = fileURL(name) else { return }
        let rows = tables[name] ?? [:]
        var data = Data("[".utf8)
        for (offset, id) in (tableOrder[name] ?? []).enumerated() {
            guard let row = rows[id] else { continue }
            if offset > 0 { data.append(contentsOf: Array(",".utf8)) }
            data.append(row)
        }
        data.append(contentsOf: Array("]".utf8))
        try write(data, to: url, table: name)
    }

    private func loadSettings() throws {
        guard settings == nil else { return }
        settings = [:]
        guard let url = fileURL("settings"), FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let value = try JSONValue.parse(data: Data(contentsOf: url))
            var loaded: [String: JSONValue] = [:]
            for entry in value.objectValue?.entries ?? [] { loaded[entry.key] = entry.value }
            settings = loaded
        } catch {
            settings = nil
            throw DatabaseError.corruptTable("settings", underlying: error)
        }
    }

    private func saveSettings() throws {
        guard let url = fileURL("settings") else { return }
        let object = JSONObject((settings ?? [:]).sorted { $0.key < $1.key }.map { ($0.key, $0.value) })
        try write(Data(JSONValue.object(object).serialized().utf8), to: url, table: "settings")
    }

    private func write(_ data: Data, to url: URL, table: String) throws {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            throw DatabaseError.writeFailed(table, underlying: error)
        }
    }
}
