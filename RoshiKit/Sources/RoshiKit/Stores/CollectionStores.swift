import Foundation
import Observation

private func trimmed(_ name: String) -> String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Request collections and saved requests.
///
/// Unlike the web store this does not reach into the composer/provider stores:
/// callers pass the composer snapshot and selection in, and use the returned
/// values to update the composer's saved-request context.
@MainActor @Observable
public final class CollectionStore {
    private let database: AppDatabase
    public private(set) var collections: [Collection] = []
    public private(set) var savedRequests: [SavedRequest] = []
    public private(set) var loaded = false

    public init(database: AppDatabase) {
        self.database = database
    }

    static func sortedCollections(_ collections: [Collection]) -> [Collection] {
        collections.sorted {
            $0.sortOrder != $1.sortOrder
                ? $0.sortOrder < $1.sortOrder : $0.name.localizedCompare($1.name) == .orderedAscending
        }
    }

    static func sortedSavedRequests(_ requests: [SavedRequest]) -> [SavedRequest] {
        requests.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func load() async throws {
        guard !loaded else { return }
        let storedCollections = try await database.all(Collection.self).filter { $0.kind != .templates }
        let visibleIds = Set(storedCollections.map(\.id))
        let storedRequests = try await database.all(SavedRequest.self).filter {
            $0.isTemplate != true && ($0.collectionId == nil || visibleIds.contains($0.collectionId!))
        }
        collections = Self.sortedCollections(storedCollections)
        savedRequests = Self.sortedSavedRequests(storedRequests)
        loaded = true
    }

    public func savedRequests(in collectionId: String?) -> [SavedRequest] {
        savedRequests.filter { $0.collectionId == collectionId }
    }

    @discardableResult
    public func addCollection(name: String) async throws -> Collection {
        let name = trimmed(name)
        guard !name.isEmpty else { throw AppError("COLLECTION_NAME_REQUIRED") }
        let collection = Collection(name: name, sortOrder: collections.count)
        try await database.put(collection)
        collections = Self.sortedCollections(collections + [collection])
        return collection
    }

    public func renameCollection(_ id: String, name: String) async throws {
        let name = trimmed(name)
        guard !name.isEmpty else { throw AppError("COLLECTION_NAME_REQUIRED") }
        guard var collection = collections.first(where: { $0.id == id }) else { return }
        collection.name = name
        try await database.put(collection)
        collections = Self.sortedCollections(collections.map { $0.id == id ? collection : $0 })
    }

    /// Deletes the collection and its saved requests; returns the deleted request ids.
    @discardableResult
    public func deleteCollection(_ id: String) async throws -> Set<String> {
        if collections.first(where: { $0.id == id })?.kind == .templates { return [] }
        let deleted = Set(savedRequests.filter { $0.collectionId == id }.map(\.id))
        let storedIds = try await database.all(SavedRequest.self).filter { $0.collectionId == id }.map(\.id)
        try await database.bulkDelete(SavedRequest.self, ids: storedIds)
        try await database.delete(Collection.self, id: id)
        collections.removeAll { $0.id == id }
        savedRequests.removeAll { $0.collectionId == id }
        return deleted
    }

    @discardableResult
    public func saveRequest(
        collectionId: String?, name: String, provider: ProviderConfig?, modelId: String?,
        snapshot: SavedRequestSnapshot
    ) async throws -> SavedRequest {
        let name = trimmed(name)
        guard !name.isEmpty else { throw AppError("SAVED_REQUEST_NAME_REQUIRED") }
        guard let provider else { throw AppError("PROVIDER_REQUIRED") }
        let request = SavedRequest(
            collectionId: collectionId, name: name, providerId: provider.id, providerName: provider.name,
            modelId: modelId ?? provider.models.first?.id ?? "", request: snapshot)
        try await database.put(request)
        savedRequests = Self.sortedSavedRequests(savedRequests + [request])
        return request
    }

    /// Overwrite a saved request with the current composer state.
    @discardableResult
    public func updateSavedRequest(
        _ id: String, name: String, provider: ProviderConfig?, modelId: String?, snapshot: SavedRequestSnapshot
    ) async throws -> SavedRequest {
        let name = trimmed(name)
        guard !name.isEmpty else { throw AppError("SAVED_REQUEST_NAME_REQUIRED") }
        guard var existing = savedRequests.first(where: { $0.id == id }), existing.isTemplate != true else {
            throw AppError("SAVED_REQUEST_NOT_FOUND")
        }
        guard let provider else { throw AppError("PROVIDER_REQUIRED") }
        existing.name = name
        existing.providerId = provider.id
        existing.providerName = provider.name
        existing.modelId = modelId ?? provider.models.first?.id ?? ""
        existing.request = snapshot
        existing.updatedAt = Date()
        try await replace(existing)
        return existing
    }

    public func renameSavedRequest(_ id: String, name: String) async throws {
        let name = trimmed(name)
        guard !name.isEmpty else { throw AppError("SAVED_REQUEST_NAME_REQUIRED") }
        guard var existing = savedRequests.first(where: { $0.id == id }), existing.isTemplate != true else {
            throw AppError("SAVED_REQUEST_NOT_FOUND")
        }
        existing.name = name
        existing.updatedAt = Date()
        try await replace(existing)
    }

    /// Returns false when the request was already in that collection.
    @discardableResult
    public func moveSavedRequest(_ id: String, to collectionId: String?) async throws -> Bool {
        guard var existing = savedRequests.first(where: { $0.id == id }), existing.isTemplate != true else {
            throw AppError("SAVED_REQUEST_NOT_FOUND")
        }
        if existing.collectionId == collectionId { return false }
        if let collectionId, !collections.contains(where: { $0.id == collectionId }) {
            throw AppError("COLLECTION_NOT_FOUND")
        }
        existing.collectionId = collectionId
        existing.updatedAt = Date()
        try await replace(existing)
        return true
    }

    public func deleteSavedRequest(_ id: String) async throws {
        if savedRequests.first(where: { $0.id == id })?.isTemplate == true { return }
        try await database.delete(SavedRequest.self, id: id)
        savedRequests.removeAll { $0.id == id }
    }

    private func replace(_ request: SavedRequest) async throws {
        try await database.put(request)
        savedRequests = Self.sortedSavedRequests(savedRequests.map { $0.id == request.id ? request : $0 })
    }
}

/// Saved eval runs and their folders.
@MainActor @Observable
public final class EvalRunsStore {
    private let database: AppDatabase
    public private(set) var records: [EvalRunRecord] = []
    public private(set) var collections: [EvalCollection] = []
    public private(set) var loaded = false

    public init(database: AppDatabase) {
        self.database = database
    }

    static func sortedRecords(_ records: [EvalRunRecord]) -> [EvalRunRecord] {
        records.sorted { $0.createdAt > $1.createdAt }
    }

    static func sortedCollections(_ collections: [EvalCollection]) -> [EvalCollection] {
        collections.sorted {
            $0.sortOrder != $1.sortOrder
                ? $0.sortOrder < $1.sortOrder : $0.name.localizedCompare($1.name) == .orderedAscending
        }
    }

    public func load() async throws {
        records = Self.sortedRecords(try await database.all(EvalRunRecord.self))
        collections = Self.sortedCollections(try await database.all(EvalCollection.self))
        loaded = true
    }

    @discardableResult
    public func save(_ record: EvalRunRecord) async throws -> EvalRunRecord {
        try await database.put(record)
        records = Self.sortedRecords([record] + records.filter { $0.id != record.id })
        return record
    }

    public func rename(_ id: String, name: String) async throws {
        guard var record = records.first(where: { $0.id == id }) else { return }
        let name = trimmed(name)
        record.name = name.isEmpty ? nil : name
        try await database.put(record)
        records = records.map { $0.id == id ? record : $0 }
    }

    public func remove(_ id: String) async throws {
        try await database.delete(EvalRunRecord.self, id: id)
        records.removeAll { $0.id == id }
    }

    public func moveRun(_ id: String, to collectionId: String?) async throws {
        guard var record = records.first(where: { $0.id == id }) else { throw AppError("EVAL_RUN_NOT_FOUND") }
        if record.collectionId == collectionId { return }
        if let collectionId, !collections.contains(where: { $0.id == collectionId }) {
            throw AppError("EVAL_COLLECTION_NOT_FOUND")
        }
        record.collectionId = collectionId
        try await database.put(record)
        records = records.map { $0.id == id ? record : $0 }
    }

    public func clearAll() async throws {
        try await database.clear(EvalRunRecord.self)
        records = []
    }

    @discardableResult
    public func addCollection(name: String) async throws -> EvalCollection {
        let name = trimmed(name)
        guard !name.isEmpty else { throw AppError("EVAL_COLLECTION_NAME_REQUIRED") }
        let collection = EvalCollection(name: name, sortOrder: collections.count)
        try await database.put(collection)
        collections = Self.sortedCollections(collections + [collection])
        return collection
    }

    public func renameCollection(_ id: String, name: String) async throws {
        let name = trimmed(name)
        guard !name.isEmpty else { throw AppError("EVAL_COLLECTION_NAME_REQUIRED") }
        guard var collection = collections.first(where: { $0.id == id }) else { return }
        collection.name = name
        try await database.put(collection)
        collections = Self.sortedCollections(collections.map { $0.id == id ? collection : $0 })
    }

    public func deleteCollection(_ id: String) async throws {
        let runIds = try await database.all(EvalRunRecord.self).filter { $0.collectionId == id }.map(\.id)
        try await database.bulkDelete(EvalRunRecord.self, ids: runIds)
        try await database.delete(EvalCollection.self, id: id)
        collections.removeAll { $0.id == id }
        records.removeAll { $0.collectionId == id }
    }
}
