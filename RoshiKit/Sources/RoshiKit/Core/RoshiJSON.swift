import Foundation

/// Coders shared by persistence and import/export. Dates use ISO 8601 with
/// milliseconds, matching `JSON.stringify(new Date())` in the web app. Object
/// keys keep their order in both directions.
public enum RoshiJSON {
    nonisolated(unsafe) private static let fractionalFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    nonisolated(unsafe) private static let plainFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static let lock = NSLock()

    public static func formatDate(_ date: Date) -> String {
        lock.withLock { fractionalFormatter.string(from: date) }
    }

    public static func parseDate(_ string: String) -> Date? {
        lock.withLock { fractionalFormatter.date(from: string) ?? plainFormatter.date(from: string) }
    }

    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        Data(try toJSONValue(value).serialized().utf8)
    }

    public static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try fromJSONValue(type, JSONValue.parse(data: data))
    }

    public static func toJSONValue<T: Encodable>(_ value: T) throws -> JSONValue {
        try OrderedJSONCoder.encode(value)
    }

    public static func fromJSONValue<T: Decodable>(_ type: T.Type, _ value: JSONValue) throws -> T {
        try OrderedJSONCoder.decode(type, from: value)
    }
}
