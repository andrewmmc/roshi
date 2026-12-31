import Foundation
import SQLite3

/// Imports the previous Tauri app's WebKit IndexedDB and localStorage on the
/// first native launch, before Roshi seeds an empty library.
public enum LegacyWebImport {
    public static let markerKey = "legacy-webkit-import-v1"

    public struct Result: Sendable, Equatable {
        public var importedRecords: Int
        public var theme: String?
        public var language: String?

        public init(importedRecords: Int, theme: String? = nil, language: String? = nil) {
            self.importedRecords = importedRecords
            self.theme = theme
            self.language = language
        }
    }

    /// Candidate WebKit data roots for the released bundle identifier.
    public static func defaultRoots(
        containerHome: URL = FileManager.default.homeDirectoryForCurrentUser,
        realHome: URL = realUserHome()
    ) -> [URL] {
        var roots: [URL] = []
        for home in [containerHome, realHome] {
            let webkit = home.appendingPathComponent("Library/WebKit", isDirectory: true)
            for name in ["com.roshi.desktop", "Roshi"] {
                let root = webkit.appendingPathComponent(name, isDirectory: true)
                if !roots.contains(root) { roots.append(root) }
            }
        }
        return roots
    }

    public static func realUserHome() -> URL {
        if let password = getpwuid(getuid()), let directory = password.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: directory), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    /// Imports legacy data when the native library has not been created yet.
    @discardableResult
    public static func importIfNeeded(
        database: AppDatabase,
        secrets: any SecretStore,
        roots: [URL] = defaultRoots()
    ) async throws -> Result? {
        guard let directory = database.directory else { return nil }
        let providersFile = directory.appendingPathComponent("providers.json")
        if FileManager.default.fileExists(atPath: providersFile.path) { return nil }
        if (try await database.setting(markerKey, as: Bool.self)) == true { return nil }
        guard let source = locateDatabase(in: roots) else { return nil }

        let tables = try readTables(databaseURL: source.database)
        var imported = 0
        imported += try await importProviders(tables["providers"] ?? [], database: database, secrets: secrets)
        imported += try await importRecords(
            tables["history"] ?? [], as: HistoryEntry.self, database: database)
        imported += try await importRecords(
            tables["collections"] ?? [], as: Collection.self, database: database)
        imported += try await importRecords(
            tables["savedRequests"] ?? [], as: SavedRequest.self, database: database)
        imported += try await importRecords(
            tables["environments"] ?? [], as: Environment.self, database: database)
        imported += try await importRecords(
            tables["evalRuns"] ?? [], as: EvalRunRecord.self, database: database)
        imported += try await importRecords(
            tables["evalCollections"] ?? [], as: EvalCollection.self, database: database)
        imported += try await importSettings(tables["settings"] ?? [], database: database)

        let preferences = readPreferences(localStorage: source.localStorage)
        try await database.setSetting(markerKey, encoding: true)
        return Result(importedRecords: imported, theme: preferences.theme, language: preferences.language)
    }

    struct LocatedDatabase {
        var database: URL
        var localStorage: URL?
    }

    static func locateDatabase(in roots: [URL]) -> LocatedDatabase? {
        let fileManager = FileManager.default
        for root in roots {
            guard
                let enumerator = fileManager.enumerator(
                    at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            else { continue }
            for case let url as URL in enumerator where url.lastPathComponent == "IndexedDB.sqlite3" {
                guard databaseLooksLikeRoshi(url) else { continue }
                return LocatedDatabase(database: url, localStorage: findLocalStorage(near: url))
            }
        }
        return nil
    }

    static func findLocalStorage(near database: URL) -> URL? {
        var directory = database.deletingLastPathComponent()
        for _ in 0..<4 {
            let candidate = directory.appendingPathComponent("LocalStorage/localstorage.sqlite3")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            directory.deleteLastPathComponent()
        }
        return nil
    }

    static func databaseLooksLikeRoshi(_ url: URL) -> Bool {
        (try? withDatabase(url) { db in
            let names = try queryStrings(db, "SELECT name FROM ObjectStoreInfo")
            return names.contains("providers") && names.contains("history") && names.contains("settings")
        }) ?? false
    }

    static func readTables(databaseURL: URL) throws -> [String: [JSONValue]] {
        try withDatabase(databaseURL) { db in
            var stores: [Int32: String] = [:]
            try query(db, "SELECT id, name FROM ObjectStoreInfo") { statement in
                stores[sqlite3_column_int(statement, 0)] = stringColumn(statement, 1)
            }
            var tables: [String: [JSONValue]] = [:]
            try query(db, "SELECT objectStoreID, value FROM Records") { statement in
                let storeID = sqlite3_column_int(statement, 0)
                guard let name = stores[storeID], let blob = blobColumn(statement, 1) else { return }
                if let value = try? WebKitSerializedValue.decode(blob) {
                    tables[name, default: []].append(value)
                }
            }
            return tables
        }
    }

    static func importProviders(
        _ values: [JSONValue], database: AppDatabase, secrets: any SecretStore
    ) async throws -> Int {
        var imported = 0
        for value in values {
            guard var provider = try? RoshiJSON.fromJSONValue(ProviderConfig.self, value) else { continue }
            provider = normalizeProviderConfig(provider)
            try secrets.setSecret(provider.apiKey, for: provider.id)
            provider.apiKey = ""
            try await database.put(provider)
            imported += 1
        }
        return imported
    }

    static func importRecords<T: DatabaseRecord & Decodable>(
        _ values: [JSONValue], as type: T.Type, database: AppDatabase
    ) async throws -> Int {
        var imported = 0
        for value in values {
            guard let record = try? RoshiJSON.fromJSONValue(type, value) else { continue }
            try await database.put(record)
            imported += 1
        }
        return imported
    }

    static func importSettings(_ values: [JSONValue], database: AppDatabase) async throws -> Int {
        var imported = 0
        for value in values {
            guard let key = value["key"]?.stringValue, let stored = value["value"], key != markerKey else { continue }
            try await database.setSetting(key, stored)
            imported += 1
        }
        return imported
    }

    static func readPreferences(localStorage: URL?) -> (theme: String?, language: String?) {
        guard let localStorage else { return (nil, nil) }
        let rows =
            (try? withDatabase(localStorage) { db -> [(String, String)] in
                var items: [(String, String)] = []
                try query(db, "SELECT key, value FROM ItemTable") { statement in
                    let key = stringColumn(statement, 0)
                    guard let blob = blobColumn(statement, 1),
                        let value = String(data: blob, encoding: .utf16LittleEndian)
                            ?? String(data: blob, encoding: .utf8)
                    else { return }
                    items.append((key, value))
                }
                return items
            }) ?? []
        let theme = rows.first { $0.0 == "llm-tester-theme" }?.1
        let language = rows.first { $0.0 == "roshi-language" }?.1
        return (theme, language)
    }

    static func withDatabase<T>(_ url: URL, _ body: (OpaquePointer) throws -> T) throws -> T {
        let copy = try copyDatabase(url)
        defer { try? FileManager.default.removeItem(at: copy.directory) }
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(copy.database.path, &db, flags, nil) == SQLITE_OK, let db else {
            throw DatabaseError.corruptTable("legacy", underlying: ImportError.openFailed)
        }
        defer { sqlite3_close(db) }
        return try body(db)
    }

    static func copyDatabase(_ url: URL) throws -> (directory: URL, database: URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "roshi-legacy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: destination)
        for suffix in ["-wal", "-shm"] {
            let side = URL(fileURLWithPath: url.path + suffix)
            if FileManager.default.fileExists(atPath: side.path) {
                try FileManager.default.copyItem(
                    at: side, to: URL(fileURLWithPath: destination.path + suffix))
            }
        }
        return (directory, destination)
    }

    static func query(_ db: OpaquePointer, _ sql: String, row: (OpaquePointer) throws -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw ImportError.queryFailed
        }
        defer { sqlite3_finalize(statement) }
        while sqlite3_step(statement) == SQLITE_ROW {
            try row(statement)
        }
    }

    static func queryStrings(_ db: OpaquePointer, _ sql: String) throws -> [String] {
        var values: [String] = []
        try query(db, sql) { statement in
            values.append(stringColumn(statement, 0))
        }
        return values
    }

    static func stringColumn(_ statement: OpaquePointer, _ index: Int32) -> String {
        guard let pointer = sqlite3_column_text(statement, index) else { return "" }
        return String(cString: pointer)
    }

    static func blobColumn(_ statement: OpaquePointer, _ index: Int32) -> Data? {
        guard let pointer = sqlite3_column_blob(statement, index) else { return nil }
        let count = Int(sqlite3_column_bytes(statement, index))
        return Data(bytes: pointer, count: count)
    }

    enum ImportError: Error {
        case openFailed
        case queryFailed
    }
}
