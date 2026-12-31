import Foundation
import Testing

@testable import RoshiKit

@Suite struct OrderedJSONCoderTests {
    private struct Sample: Codable, Equatable {
        enum Kind: String, Codable { case first, second }
        var zeta: Int
        var alpha: Double
        var kind: Kind
        var note: String?
        var when: Date
        var counts: [String: Int]
        var list: [Bool?]
    }

    private struct Nested: Encodable {
        enum Keys: String, CodingKey { case outer, items }
        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: Keys.self)
            var items = container.nestedUnkeyedContainer(forKey: .items)
            var outer = container.nestedContainer(keyedBy: Keys.self, forKey: .outer)
            try outer.encode("late", forKey: .items)
            try items.encode(1)
            var inner = items.nestedContainer(keyedBy: Keys.self)
            try inner.encodeNil(forKey: .outer)
        }
    }

    private let sample = Sample(
        zeta: 3, alpha: 2, kind: .second, note: nil, when: Date(timeIntervalSince1970: 1_700_000_000.5),
        counts: ["one": 1], list: [true, nil, false])

    @Test func writesFieldsInDeclarationOrder() throws {
        let text = try RoshiJSON.toJSONValue(sample).serialized()
        #expect(
            text == #"{"zeta":3,"alpha":2,"kind":"second","when":"2023-11-14T22:13:20.500Z","#
                + #""counts":{"one":1},"list":[true,null,false]}"#)
        #expect(try RoshiJSON.decode(Sample.self, from: Data(text.utf8)) == sample)
    }

    @Test func fillsNestedContainersInPlace() throws {
        #expect(
            try RoshiJSON.toJSONValue(Nested()).serialized()
                == #"{"items":[1,{"outer":null}],"outer":{"items":"late"}}"#)
    }

    @Test func convertsWholeNumbersButNotOtherTypes() throws {
        #expect(try RoshiJSON.fromJSONValue(Int.self, .double(4)) == 4)
        #expect(try RoshiJSON.fromJSONValue(Double.self, 4) == 4)
        #expect(throws: DecodingError.self) { try RoshiJSON.fromJSONValue(Int.self, 4.5) }
        #expect(throws: DecodingError.self) { try RoshiJSON.fromJSONValue(Int8.self, 400) }
        #expect(throws: DecodingError.self) { try RoshiJSON.fromJSONValue(Bool.self, 1) }
        #expect(throws: DecodingError.self) { try RoshiJSON.fromJSONValue(Int.self, true) }
        #expect(throws: DecodingError.self) { try RoshiJSON.fromJSONValue(String.self, 1) }
    }

    @Test func readsMillisecondDates() throws {
        #expect(try RoshiJSON.fromJSONValue(Date.self, 1500) == Date(timeIntervalSince1970: 1.5))
        #expect(throws: DecodingError.self) { try RoshiJSON.fromJSONValue(Date.self, "yesterday") }
    }

    @Test func reportsWhereDecodingFailed() throws {
        let value: JSONValue = ["variables": [["id": "1", "key": "k", "value": nil]], "id": "e", "name": "n"]
        do {
            _ = try RoshiJSON.fromJSONValue(Environment.self, value)
            Issue.record("Expected a decoding error")
        } catch DecodingError.valueNotFound(_, let context) {
            #expect(context.codingPath.map(\.stringValue) == ["variables", "Index 0", "value"])
        }
    }

    @Test func rejectsNumbersJSONCannotHold() {
        #expect(throws: EncodingError.self) { try RoshiJSON.toJSONValue(["x": Double.nan]) }
        #expect(throws: EncodingError.self) { try RoshiJSON.toJSONValue([Double.infinity]) }
    }

    @Test func serializesLargeWholeNumbers() throws {
        #expect(JSONValue.double(1e20).serialized() == "100000000000000000000")
        #expect(JSONValue.double(-1e19).serialized() == "-10000000000000000000")
        #expect(JSONValue.double(-0.0).serialized() == "0")
    }
}
