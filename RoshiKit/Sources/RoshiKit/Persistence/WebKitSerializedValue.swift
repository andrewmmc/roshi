import Foundation

/// Decodes WebKit's `SerializedScriptValue` blobs stored in IndexedDB.
///
/// The previous Roshi app kept Dexie records in this format. Version 15 is the
/// version written by current macOS WebKit; older versions use the same tags
/// for the values Roshi stores.
enum WebKitSerializedValue {
    static func decode(_ data: Data) throws -> JSONValue {
        var decoder = Decoder(data: data)
        let version = try decoder.readUInt32()
        guard version <= 15 else { throw DecodeError.unsupportedVersion(version) }
        let value = try decoder.readValue()
        guard decoder.isAtEnd else { throw DecodeError.truncated }
        return value
    }

    enum DecodeError: Error, Equatable {
        case unsupportedVersion(UInt32)
        case truncated
        case invalidTag(UInt8)
        case invalidString
        case invalidPoolIndex
    }

    private final class ObjectBox {
        var value: JSONValue = .null
    }

    private struct Decoder {
        let data: Data
        var offset = 0
        var strings: [String] = []
        var objects: [ObjectBox] = []

        var isAtEnd: Bool { offset == data.count }

        mutating func readValue() throws -> JSONValue {
            let tag = try readUInt8()
            switch tag {
            case 1: return try readArray()
            case 2: return try readObject()
            case 3, 4: return .null
            case 5: return .int(Int(try readInt32()))
            case 6: return .int(0)
            case 7: return .int(1)
            case 8: return .bool(false)
            case 9: return .bool(true)
            case 10: return number(try readFloat64())
            case 11:
                let millis = try readFloat64()
                return .string(RoshiJSON.formatDate(Date(timeIntervalSince1970: millis / 1000)))
            case 16: return .string(try readStringData(allowTerminator: false))
            case 17: return .string("")
            case 19:
                let index = try readObjectIndex()
                guard objects.indices.contains(index) else { throw DecodeError.invalidPoolIndex }
                return objects[index].value
            default:
                throw DecodeError.invalidTag(tag)
            }
        }

        mutating func readArray() throws -> JSONValue {
            let box = ObjectBox()
            objects.append(box)
            let length = Int(try readUInt32())
            guard length >= 0, length <= 1_000_000 else { throw DecodeError.truncated }
            var items = Array(repeating: JSONValue.null, count: length)
            while true {
                let marker = try peekUInt32()
                if marker == 0xffff_ffff {
                    _ = try readUInt32()
                    break
                }
                let index = Int(try readUInt32())
                let value = try readValue()
                if index >= items.count {
                    items.append(contentsOf: Array(repeating: JSONValue.null, count: index - items.count + 1))
                }
                items[index] = value
            }
            if try peekUInt32() == 0xffff_fffd {
                _ = try readUInt32()
                while try readOptionalString() != nil {
                    _ = try readValue()
                }
            } else if try readUInt32() != 0xffff_ffff {
                throw DecodeError.truncated
            }
            let value = JSONValue.array(items)
            box.value = value
            return value
        }

        mutating func readObject() throws -> JSONValue {
            let box = ObjectBox()
            objects.append(box)
            var object = JSONObject()
            while let key = try readOptionalString() {
                object[key] = try readValue()
            }
            let value = JSONValue.object(object)
            box.value = value
            return value
        }

        mutating func readOptionalString() throws -> String? {
            let length = try readUInt32()
            if length == 0xffff_ffff { return nil }
            return try readStringBody(length)
        }

        mutating func readStringData(allowTerminator: Bool) throws -> String {
            let length = try readUInt32()
            if allowTerminator, length == 0xffff_ffff { throw DecodeError.invalidString }
            return try readStringBody(length)
        }

        mutating func readStringBody(_ length: UInt32) throws -> String {
            if length == 0xffff_fffe {
                let index = try readStringIndex()
                guard strings.indices.contains(index) else { throw DecodeError.invalidPoolIndex }
                return strings[index]
            }
            let eightBit = length & 0x8000_0000 != 0
            let count = Int(length & 0x7fff_ffff)
            guard count <= 16_000_000 else { throw DecodeError.invalidString }
            let byteCount = eightBit ? count : count * 2
            let bytes = try readBytes(byteCount)
            let string: String
            if eightBit {
                guard let decoded = String(data: bytes, encoding: .utf8) ?? String(data: bytes, encoding: .isoLatin1)
                else { throw DecodeError.invalidString }
                string = decoded
            } else {
                guard let decoded = String(data: bytes, encoding: .utf16LittleEndian) else {
                    throw DecodeError.invalidString
                }
                string = decoded
            }
            strings.append(string)
            return string
        }

        mutating func readStringIndex() throws -> Int {
            try readPoolIndex(strings.count)
        }

        mutating func readObjectIndex() throws -> Int {
            try readPoolIndex(objects.count)
        }

        mutating func readPoolIndex(_ size: Int) throws -> Int {
            if size <= 0xff { return Int(try readUInt8()) }
            if size <= 0xffff {
                let bytes = try readBytes(2)
                return Int(bytes[bytes.startIndex]) | Int(bytes[bytes.startIndex + 1]) << 8
            }
            return Int(try readUInt32())
        }

        mutating func readUInt8() throws -> UInt8 {
            let bytes = try readBytes(1)
            return bytes[bytes.startIndex]
        }

        mutating func readUInt32() throws -> UInt32 {
            let bytes = try readBytes(4)
            return UInt32(bytes[bytes.startIndex])
                | UInt32(bytes[bytes.startIndex + 1]) << 8
                | UInt32(bytes[bytes.startIndex + 2]) << 16
                | UInt32(bytes[bytes.startIndex + 3]) << 24
        }

        mutating func peekUInt32() throws -> UInt32 {
            let saved = offset
            let value = try readUInt32()
            offset = saved
            return value
        }

        mutating func readInt32() throws -> Int32 {
            Int32(bitPattern: try readUInt32())
        }

        mutating func readFloat64() throws -> Double {
            let bytes = try readBytes(8)
            var value: UInt64 = 0
            for index in 0..<8 {
                value |= UInt64(bytes[bytes.startIndex + index]) << (8 * index)
            }
            return Double(bitPattern: value)
        }

        mutating func readBytes(_ count: Int) throws -> Data {
            guard count >= 0, offset + count <= data.count else { throw DecodeError.truncated }
            let slice = data.subdata(in: offset..<(offset + count))
            offset += count
            return slice
        }

        func number(_ value: Double) -> JSONValue {
            if value.rounded() == value, abs(value) < 9_007_199_254_740_992 {
                return .int(Int(value))
            }
            return .double(value)
        }
    }
}
