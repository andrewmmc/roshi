import Foundation
import SQLite3
import Testing

@testable import RoshiKit

@Suite struct LegacyWebImportTests {
    @Test func decodesProviderHistoryAndSessionFromThePreviousApp() throws {
        let provider = try RoshiJSON.fromJSONValue(
            ProviderConfig.self, WebKitSerializedValue.decode(fixture("openai-provider.bin")))
        #expect(provider.name == "OpenAI")
        #expect(provider.apiKey == "legacy-upgrade-key")
        #expect(provider.id == "XSEYzyZM8k0ZLPcyDHHeS")
        #expect(provider.models.map(\.id) == ["gpt-6-luna-healthcare"])
        #expect(provider.models.first?.displayName == "GPT-6 Luna Healthcare")
        #expect(provider.models.first?.name == "gpt-6-luna-healthcare")

        let history = try RoshiJSON.fromJSONValue(
            HistoryEntry.self, WebKitSerializedValue.decode(fixture("history.bin")))
        #expect(history.statusCode == 401)
        #expect(history.request.messages.first?.content == "Upgrade migration sample")
        #expect(history.createdAt.timeIntervalSince1970 == 1_798_142_307.673)
        #expect(history.error?.contains("HTTP 401") == true)

        let session = try WebKitSerializedValue.decode(fixture("request-session.bin"))
        #expect(session["key"]?.stringValue == "request-session-v1")
        let tabs = try #require(session["value"]?["tabs"]?.arrayValue)
        #expect(tabs.first?["label"]?.stringValue == "Upgrade migration samp…")
        #expect(tabs.first?["selection"]?["modelId"]?.stringValue == "gpt-6-luna-healthcare")
    }

    @Test func importsLegacyLibraryBeforeNativeDataExists() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(
            "roshi-legacy-\(makeID())", isDirectory: true)
        let native = root.appendingPathComponent("native", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let webkit = root.appendingPathComponent(
            "Library/WebKit/com.roshi.desktop/WebsiteData/Default/origin/origin", isDirectory: true)
        let databaseURL = webkit.appendingPathComponent("IndexedDB/db/IndexedDB.sqlite3")
        try writeIndexedDB(
            at: databaseURL,
            records: [
                ("providers", try fixture("openai-provider.bin")),
                ("history", try fixture("history.bin")),
                ("settings", try fixture("request-session.bin")),
                ("settings", try fixture("provider-selection.bin")),
                ("settings", try fixture("model-market.bin")),
            ])
        try writeLocalStorage(
            at: webkit.appendingPathComponent("LocalStorage/localstorage.sqlite3"),
            items: ["llm-tester-theme": "dark", "roshi-language": "zh-TW"])

        let database = AppDatabase(directory: native)
        let secrets = InMemorySecretStore()
        let result = try #require(
            try await LegacyWebImport.importIfNeeded(
                database: database, secrets: secrets,
                roots: [root.appendingPathComponent("Library/WebKit/com.roshi.desktop")]))

        #expect(result.importedRecords >= 5)
        #expect(result.theme == "dark")
        #expect(result.language == "zh-TW")
        let providers = try await database.all(ProviderConfig.self)
        #expect(providers.map(\.name) == ["OpenAI"])
        #expect(providers.first?.apiKey == "")
        #expect(secrets.secret(for: "XSEYzyZM8k0ZLPcyDHHeS") == "legacy-upgrade-key")
        let history = try await database.all(HistoryEntry.self)
        #expect(history.first?.request.messages.first?.content == "Upgrade migration sample")
        #expect(try await database.setting("request-session-v1")?["activeTabId"]?.stringValue != nil)
        #expect(try await database.setting("model-market-migrated-v1", as: Bool.self) == true)
        #expect(try await database.setting(LegacyWebImport.markerKey, as: Bool.self) == true)

        let again = try await LegacyWebImport.importIfNeeded(
            database: database, secrets: secrets,
            roots: [root.appendingPathComponent("Library/WebKit/com.roshi.desktop")])
        #expect(again == nil)
    }

    @Test func leavesAnExistingNativeLibraryUntouched() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "roshi-native-\(makeID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = AppDatabase(directory: directory)
        let existing = ProviderConfig(
            id: "existing", name: "Existing", type: .openAICompatible, baseUrl: "https://example.com",
            auth: ProviderAuth(type: .bearer), apiKey: "", endpoints: ProviderEndpoints(chat: "/chat"),
            isBuiltIn: false)
        try await database.put(existing)

        let result = try await LegacyWebImport.importIfNeeded(
            database: database, secrets: InMemorySecretStore(), roots: [])
        #expect(result == nil)
        #expect(try await database.all(ProviderConfig.self).map(\.id) == ["existing"])
    }

    @Test func rejectsTruncatedSerializedValues() {
        #expect(throws: WebKitSerializedValue.DecodeError.self) {
            _ = try WebKitSerializedValue.decode(Data([0x0f, 0x00]))
        }
    }

    private func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    private func writeIndexedDB(at url: URL, records: [(String, Data)]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var opened: OpaquePointer?
        #expect(sqlite3_open(url.path, &opened) == SQLITE_OK)
        let db = try #require(opened)
        defer { sqlite3_close(db) }
        try exec(db, "CREATE TABLE ObjectStoreInfo (id INTEGER PRIMARY KEY, name TEXT NOT NULL)")
        try exec(db, "CREATE TABLE Records (objectStoreID INTEGER NOT NULL, value BLOB NOT NULL)")
        var storeIDs: [String: Int] = [:]
        for (store, value) in records {
            let storeID: Int
            if let existing = storeIDs[store] {
                storeID = existing
            } else {
                storeID = storeIDs.count + 1
                storeIDs[store] = storeID
                try exec(db, "INSERT INTO ObjectStoreInfo (id, name) VALUES (\(storeID), '\(store)')")
            }
            var prepared: OpaquePointer?
            #expect(
                sqlite3_prepare_v2(db, "INSERT INTO Records (objectStoreID, value) VALUES (?, ?)", -1, &prepared, nil)
                    == SQLITE_OK)
            let statement = try #require(prepared)
            defer { sqlite3_finalize(statement) }
            sqlite3_bind_int(statement, 1, Int32(storeID))
            _ = value.withUnsafeBytes { buffer in
                sqlite3_bind_blob(
                    statement, 2, buffer.baseAddress, Int32(value.count),
                    unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            }
            #expect(sqlite3_step(statement) == SQLITE_DONE)
        }
    }

    private func writeLocalStorage(at url: URL, items: [String: String]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var opened: OpaquePointer?
        #expect(sqlite3_open(url.path, &opened) == SQLITE_OK)
        let db = try #require(opened)
        defer { sqlite3_close(db) }
        try exec(db, "CREATE TABLE ItemTable (key TEXT NOT NULL, value BLOB NOT NULL)")
        for (key, value) in items {
            let data = try #require(value.data(using: .utf16LittleEndian))
            var prepared: OpaquePointer?
            #expect(
                sqlite3_prepare_v2(db, "INSERT INTO ItemTable (key, value) VALUES (?, ?)", -1, &prepared, nil)
                    == SQLITE_OK)
            let statement = try #require(prepared)
            defer { sqlite3_finalize(statement) }
            sqlite3_bind_text(statement, 1, key, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            _ = data.withUnsafeBytes { buffer in
                sqlite3_bind_blob(
                    statement, 2, buffer.baseAddress, Int32(data.count),
                    unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            }
            #expect(sqlite3_step(statement) == SQLITE_DONE)
        }
    }

    private func exec(_ db: OpaquePointer, _ sql: String) throws {
        #expect(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
    }
}
