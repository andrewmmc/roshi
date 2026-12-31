import Foundation
import Testing

@testable import RoshiKit

@Suite struct PersistenceTests {
    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("roshi-tests-\(makeID())", isDirectory: true)
    }

    private func sampleEnvironment(_ name: String) -> Environment {
        Environment(
            name: name, variables: [EnvironmentVariable(key: "host", value: "x")],
            createdAt: Date(timeIntervalSince1970: 1_700_000_000.123))
    }

    @Test func putGetDeleteRoundTripsThroughDisk() async throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = AppDatabase(directory: directory)
        let first = sampleEnvironment("Dev")
        let second = sampleEnvironment("Prod")
        try await database.bulkPut([first, second])
        var updated = first
        updated.name = "Development"
        try await database.put(updated)

        let reopened = AppDatabase(directory: directory)
        let all = try await reopened.all(Environment.self)
        #expect(all.map(\.name) == ["Development", "Prod"])
        #expect(all[0].createdAt == first.createdAt)

        try await reopened.delete(Environment.self, id: first.id)
        #expect(try await reopened.get(Environment.self, id: first.id) == nil)
        #expect(try await AppDatabase(directory: directory).all(Environment.self).count == 1)
    }

    @Test func historyKeepsKeyOrderThroughDisk() async throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let body =
            #"{"model":"m","messages":[{"role":"user","content":"Hi"}],"zeta":1,"alpha":{"y":true,"b":null,"x":0.5}}"#
        let headers = OrderedHeaders([
            ("x-request-id", "1"), ("content-type", "application/json"), ("date", "now"), ("Accept", "*/*"),
        ])
        let entry = HistoryEntry(
            providerId: "p", providerName: "P", modelId: "m",
            request: NormalizedRequest(messages: [], model: "m", temperature: 1, stream: false),
            rawRequest: try JSONValue.parse(body), requestHeaders: headers, responseHeaders: headers,
            rawResponse: try JSONValue.parse(body), durationMs: 12.5,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000.123))
        try await AppDatabase(directory: directory).put(entry)

        let saved = try #require(try await AppDatabase(directory: directory).get(HistoryEntry.self, id: entry.id))
        #expect(saved == entry)
        #expect(saved.rawRequest.serialized() == body)
        #expect(saved.rawResponse?.serialized() == body)
        #expect(saved.requestHeaders?.entries.map(\.key) == headers.entries.map(\.key))
        #expect(saved.responseHeaders?.entries.map(\.key) == headers.entries.map(\.key))
    }

    @Test func settingsPersistArbitraryJSON() async throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = AppDatabase(directory: directory)
        try await database.setSetting("selected", ["providerId": "p1", "modelId": nil])
        try await database.setSetting("theme", encoding: "dark")
        let reopened = AppDatabase(directory: directory)
        #expect(try await reopened.setting("selected")?["providerId"]?.stringValue == "p1")
        #expect(try await reopened.setting("theme", as: String.self) == "dark")
        try await reopened.setSetting("theme", nil)
        #expect(try await reopened.setting("theme") == nil)
    }

    @Test func corruptTableThrows() async throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("[{".utf8).write(to: directory.appendingPathComponent("environments.json"))
        await #expect(throws: DatabaseError.self) { try await AppDatabase(directory: directory).all(Environment.self) }
    }

    @Test func deleteEverythingRemovesFiles() async throws {
        let directory = makeDirectory()
        let database = AppDatabase(directory: directory)
        try await database.put(sampleEnvironment("A"))
        try await database.deleteEverything()
        #expect(!FileManager.default.fileExists(atPath: directory.path))
        #expect(try await database.all(Environment.self).isEmpty)
    }

    @Test func decodesWebExportDates() throws {
        let json =
            #"{"id":"e","name":"x","variables":[],"createdAt":"2026-01-02T03:04:05.678Z","updatedAt":"2026-01-02T03:04:05Z"}"#
        let environment = try RoshiJSON.decode(Environment.self, from: Data(json.utf8))
        #expect(RoshiJSON.formatDate(environment.createdAt) == "2026-01-02T03:04:05.678Z")
    }

    @Test func inMemorySecretStore() throws {
        let store = InMemorySecretStore()
        try store.setSecret("k", for: "p")
        #expect(store.secret(for: "p") == "k")
        try store.setSecret("", for: "p")
        #expect(store.secret(for: "p") == nil)
    }
}
