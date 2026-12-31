import Foundation

/// Editable header row in the UI.
public struct HeaderEntry: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var key: String
    public var value: String

    public init(id: String = makeID(), key: String = "", value: String = "") {
        self.id = id
        self.key = key
        self.value = value
    }
}

/// Header pair as persisted on history / saved requests.
public struct HistoryHeaderEntry: Codable, Sendable, Hashable {
    public var key: String
    public var value: String

    public init(key: String, value: String) {
        self.key = key
        self.value = value
    }
}

/// Insertion-ordered header map with case-insensitive keys: setting a key that
/// differs only by case replaces the earlier entry (keeping the new casing).
public struct OrderedHeaders: Sendable, Hashable, Sequence, ExpressibleByDictionaryLiteral {
    public private(set) var entries: [HistoryHeaderEntry] = []

    public init() {}

    public init(_ pairs: [(String, String)]) {
        for (key, value) in pairs { self[key] = value }
    }

    public init(dictionaryLiteral elements: (String, String)...) {
        self.init(elements)
    }

    /// `HTTPURLResponse` gives its fields in random order. Like `Headers` in a browser, this uses lowercase names in
    /// alphabetical order.
    public init(responseFields: [AnyHashable: Any]) {
        self.init(responseFields.map { ("\($0)".lowercased(), "\($1)") }.sorted { $0.0 < $1.0 })
    }

    public var isEmpty: Bool { entries.isEmpty }
    public var count: Int { entries.count }
    public var keys: [String] { entries.map(\.key) }

    public subscript(key: String) -> String? {
        get { entries.first { $0.key.lowercased() == key.lowercased() }?.value }
        set {
            let lower = key.lowercased()
            if let index = entries.firstIndex(where: { $0.key.lowercased() == lower }) {
                entries.remove(at: index)
                if let newValue { entries.insert(HistoryHeaderEntry(key: key, value: newValue), at: index) }
            } else if let newValue {
                entries.append(HistoryHeaderEntry(key: key, value: newValue))
            }
        }
    }

    public func makeIterator() -> IndexingIterator<[HistoryHeaderEntry]> { entries.makeIterator() }

    public var asJSON: JSONValue {
        .object(JSONObject(entries.map { ($0.key, JSONValue.string($0.value)) }))
    }

    public var dictionary: [String: String] {
        Dictionary(entries.map { ($0.key, $0.value) }, uniquingKeysWith: { _, last in last })
    }
}

extension OrderedHeaders: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyCodingKey.self)
        self.init()
        for key in container.allKeys {
            self[key.stringValue] = try container.decode(String.self, forKey: key)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: AnyCodingKey.self)
        for entry in entries { try container.encode(entry.value, forKey: AnyCodingKey(entry.key)) }
    }
}

/// HTTP field names are case-insensitive; later records override earlier ones.
public func mergeHeaderRecords(_ records: OrderedHeaders?...) -> OrderedHeaders {
    var merged = OrderedHeaders()
    for record in records {
        for entry in record ?? OrderedHeaders() { merged[entry.key] = entry.value }
    }
    return merged
}

public func headersToRecord(_ headers: [HeaderEntry]) -> OrderedHeaders {
    headersToRecord(headers.map { HistoryHeaderEntry(key: $0.key, value: $0.value) })
}

public func headersToRecord(_ headers: [HistoryHeaderEntry]) -> OrderedHeaders {
    var record = OrderedHeaders()
    for header in headers {
        let key = header.key.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty { record[key] = header.value }
    }
    return record
}

public func headersToHistoryEntries(_ headers: [HeaderEntry]) -> [HistoryHeaderEntry] {
    headersToRecord(headers).entries
}

public func historyEntriesToHeaders(_ headers: [HistoryHeaderEntry] = []) -> [HeaderEntry] {
    let entries =
        headers
        .filter { !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        .map { HeaderEntry(key: $0.key, value: $0.value) }
    return entries.isEmpty ? [HeaderEntry()] : entries
}

public func recordToHeaders(_ record: OrderedHeaders = OrderedHeaders()) -> [HeaderEntry] {
    let entries = record.map { HeaderEntry(key: $0.key, value: $0.value) }
    return entries.isEmpty ? [HeaderEntry()] : entries
}
