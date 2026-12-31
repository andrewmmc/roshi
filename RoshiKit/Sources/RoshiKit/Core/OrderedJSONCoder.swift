import Foundation

/// Turns Codable values into `JSONValue` and back. Foundation's JSON coders do not keep object keys in order, which
/// would shuffle saved request bodies, response bodies, and headers.
enum OrderedJSONCoder {
    static func encode<T: Encodable>(_ value: T) throws -> JSONValue {
        try EncodingNode.box(value, path: []).resolved
    }

    static func decode<T: Decodable>(_ type: T.Type, from value: JSONValue) throws -> T {
        try ValueDecoder(value: value, codingPath: []).unbox(type)
    }
}

// MARK: - Encoding

/// A value under construction. Nested containers keep a reference and fill it in later.
private final class EncodingNode {
    private enum Content {
        case value(JSONValue)
        case array([EncodingNode])
        case object(keys: [String], nodes: [String: EncodingNode])
    }

    private var content: Content?

    init() {}
    init(_ value: JSONValue) { content = .value(value) }

    var resolved: JSONValue {
        switch content {
        case nil: .object(JSONObject())
        case .value(let value): value
        case .array(let nodes): .array(nodes.map(\.resolved))
        case .object(let keys, let nodes): .object(JSONObject(keys.map { ($0, nodes[$0]!.resolved) }))
        }
    }

    var count: Int {
        if case .array(let nodes) = content { return nodes.count }
        return 0
    }

    func becomeObject() {
        if case .object = content { return }
        content = .object(keys: [], nodes: [:])
    }

    func becomeArray() {
        if case .array = content { return }
        content = .array([])
    }

    func become(_ node: EncodingNode) { content = node.content }

    func append(_ node: EncodingNode) {
        guard case .array(var nodes) = content else { return }
        content = nil
        nodes.append(node)
        content = .array(nodes)
    }

    func set(_ node: EncodingNode, for key: String) {
        guard case .object(var keys, var nodes) = content else { return }
        content = nil
        if nodes.updateValue(node, forKey: key) == nil { keys.append(key) }
        content = .object(keys: keys, nodes: nodes)
    }

    static func box<T: Encodable>(_ value: T, path: [any CodingKey]) throws -> EncodingNode {
        switch value {
        case let value as JSONValue: return EncodingNode(value)
        case let value as String: return EncodingNode(.string(value))
        case let value as Bool: return EncodingNode(.bool(value))
        case let value as any BinaryInteger:
            return EncodingNode(Int(exactly: value).map(JSONValue.int) ?? .double(Double(value)))
        case let value as any BinaryFloatingPoint:
            let double = Double(value)
            guard double.isFinite else {
                throw EncodingError.invalidValue(
                    value, .init(codingPath: path, debugDescription: "JSON has no value for \(double)"))
            }
            return EncodingNode(.number(double))
        case let value as Date: return EncodingNode(.string(RoshiJSON.formatDate(value)))
        default:
            let node = EncodingNode()
            try value.encode(to: NodeEncoder(node: node, codingPath: path))
            return node
        }
    }
}

private struct NodeEncoder: Encoder, SingleValueEncodingContainer {
    let node: EncodingNode
    let codingPath: [any CodingKey]
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        KeyedEncodingContainer(KeyedEncoder(node: node, codingPath: codingPath))
    }

    func unkeyedContainer() -> any UnkeyedEncodingContainer { UnkeyedEncoder(node: node, codingPath: codingPath) }
    func singleValueContainer() -> any SingleValueEncodingContainer { self }

    func encodeNil() { node.become(EncodingNode(.null)) }
    func encode<T: Encodable>(_ value: T) throws { node.become(try EncodingNode.box(value, path: codingPath)) }
}

private struct KeyedEncoder<Key: CodingKey>: KeyedEncodingContainerProtocol {
    let node: EncodingNode
    let codingPath: [any CodingKey]

    init(node: EncodingNode, codingPath: [any CodingKey]) {
        self.node = node
        self.codingPath = codingPath
        node.becomeObject()
    }

    func encodeNil(forKey key: Key) { node.set(EncodingNode(.null), for: key.stringValue) }

    func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
        node.set(try EncodingNode.box(value, path: codingPath + [key]), for: key.stringValue)
    }

    func nestedContainer<Nested: CodingKey>(
        keyedBy type: Nested.Type, forKey key: Key
    ) -> KeyedEncodingContainer<Nested> {
        nestedEncoder(key).container(keyedBy: type)
    }

    func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
        nestedEncoder(key).unkeyedContainer()
    }

    func superEncoder() -> any Encoder { nestedEncoder(AnyCodingKey("super")) }
    func superEncoder(forKey key: Key) -> any Encoder { nestedEncoder(key) }

    private func nestedEncoder(_ key: any CodingKey) -> NodeEncoder {
        let child = EncodingNode()
        node.set(child, for: key.stringValue)
        return NodeEncoder(node: child, codingPath: codingPath + [key])
    }
}

private struct UnkeyedEncoder: UnkeyedEncodingContainer {
    let node: EncodingNode
    let codingPath: [any CodingKey]
    var count: Int { node.count }

    init(node: EncodingNode, codingPath: [any CodingKey]) {
        self.node = node
        self.codingPath = codingPath
        node.becomeArray()
    }

    func encodeNil() { node.append(EncodingNode(.null)) }

    func encode<T: Encodable>(_ value: T) throws {
        node.append(try EncodingNode.box(value, path: codingPath + [AnyCodingKey(index: count)]))
    }

    func nestedContainer<Nested: CodingKey>(keyedBy type: Nested.Type) -> KeyedEncodingContainer<Nested> {
        nestedEncoder().container(keyedBy: type)
    }

    func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer { nestedEncoder().unkeyedContainer() }
    func superEncoder() -> any Encoder { nestedEncoder() }

    private func nestedEncoder() -> NodeEncoder {
        let path = codingPath + [AnyCodingKey(index: count)]
        let child = EncodingNode()
        node.append(child)
        return NodeEncoder(node: child, codingPath: path)
    }
}

// MARK: - Decoding

private struct ValueDecoder: Decoder, SingleValueDecodingContainer {
    let value: JSONValue
    let codingPath: [any CodingKey]
    var userInfo: [CodingUserInfoKey: Any] { [:] }

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        guard case .object(let object) = value else { throw mismatch(JSONObject.self) }
        return KeyedDecodingContainer(KeyedDecoder(object: object, codingPath: codingPath))
    }

    func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
        guard case .array(let values) = value else { throw mismatch([JSONValue].self) }
        return UnkeyedDecoder(values: values, codingPath: codingPath)
    }

    func singleValueContainer() -> any SingleValueDecodingContainer { self }

    func decodeNil() -> Bool { value.isNull }
    func decode<T: Decodable>(_ type: T.Type) throws -> T { try unbox(type) }

    func unbox<T: Decodable>(_ type: T.Type) throws -> T {
        let result: Any?
        switch type {
        case is JSONValue.Type: result = value
        case is String.Type: result = value.stringValue
        case is Bool.Type: result = value.boolValue
        case is Double.Type: result = value.doubleValue
        case is Float.Type: result = value.doubleValue.map { Float($0) }
        case let integer as any FixedWidthInteger.Type: result = self.integer(integer)
        case is Date.Type: result = try date()
        default: return try T(from: self)
        }
        guard let result = result as? T else { throw mismatch(type) }
        return result
    }

    private func integer<I: FixedWidthInteger>(_ type: I.Type) -> I? {
        switch value {
        case .int(let value): I(exactly: value)
        case .double(let value): I(exactly: value)
        default: nil
        }
    }

    /// The web app stores ISO 8601 strings, and older exports use milliseconds.
    private func date() throws -> Date? {
        if let milliseconds = value.doubleValue { return Date(timeIntervalSince1970: milliseconds / 1000) }
        guard let string = value.stringValue else { return nil }
        guard let date = RoshiJSON.parseDate(string) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: codingPath, debugDescription: "Invalid ISO 8601 date: \(string)"))
        }
        return date
    }

    private func mismatch(_ type: Any.Type) -> DecodingError {
        let context = DecodingError.Context(codingPath: codingPath, debugDescription: "Expected \(type)")
        return value.isNull ? .valueNotFound(type, context) : .typeMismatch(type, context)
    }
}

private struct KeyedDecoder<Key: CodingKey>: KeyedDecodingContainerProtocol {
    let object: JSONObject
    let codingPath: [any CodingKey]
    var allKeys: [Key] { object.keys.compactMap(Key.init(stringValue:)) }

    func contains(_ key: Key) -> Bool { object[key.stringValue] != nil }
    func decodeNil(forKey key: Key) throws -> Bool { try decoder(key).decodeNil() }
    func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T { try decoder(key).unbox(type) }

    func nestedContainer<Nested: CodingKey>(
        keyedBy type: Nested.Type, forKey key: Key
    ) throws -> KeyedDecodingContainer<Nested> {
        try decoder(key).container(keyedBy: type)
    }

    func nestedUnkeyedContainer(forKey key: Key) throws -> any UnkeyedDecodingContainer {
        try decoder(key).unkeyedContainer()
    }

    func superDecoder() throws -> any Decoder { try decoder(AnyCodingKey("super")) }
    func superDecoder(forKey key: Key) throws -> any Decoder { try decoder(key) }

    private func decoder(_ key: any CodingKey) throws -> ValueDecoder {
        guard let value = object[key.stringValue] else {
            throw DecodingError.keyNotFound(
                key, .init(codingPath: codingPath, debugDescription: "No value for key \"\(key.stringValue)\""))
        }
        return ValueDecoder(value: value, codingPath: codingPath + [key])
    }
}

private struct UnkeyedDecoder: UnkeyedDecodingContainer {
    let values: [JSONValue]
    let codingPath: [any CodingKey]
    private(set) var currentIndex = 0

    init(values: [JSONValue], codingPath: [any CodingKey]) {
        self.values = values
        self.codingPath = codingPath
    }

    var count: Int? { values.count }
    var isAtEnd: Bool { currentIndex >= values.count }

    mutating func decodeNil() throws -> Bool {
        guard try decoder().decodeNil() else { return false }
        currentIndex += 1
        return true
    }

    mutating func decode<T: Decodable>(_ type: T.Type) throws -> T { try advance { try $0.unbox(type) } }

    mutating func nestedContainer<Nested: CodingKey>(
        keyedBy type: Nested.Type
    ) throws -> KeyedDecodingContainer<Nested> {
        try advance { try $0.container(keyedBy: type) }
    }

    mutating func nestedUnkeyedContainer() throws -> any UnkeyedDecodingContainer {
        try advance { try $0.unkeyedContainer() }
    }

    mutating func superDecoder() throws -> any Decoder { try advance { $0 } }

    private mutating func advance<T>(_ body: (ValueDecoder) throws -> T) throws -> T {
        let result = try body(decoder())
        currentIndex += 1
        return result
    }

    private func decoder() throws -> ValueDecoder {
        let path = codingPath + [AnyCodingKey(index: currentIndex)]
        guard !isAtEnd else {
            throw DecodingError.valueNotFound(
                JSONValue.self, .init(codingPath: path, debugDescription: "The array has no more values"))
        }
        return ValueDecoder(value: values[currentIndex], codingPath: path)
    }
}
