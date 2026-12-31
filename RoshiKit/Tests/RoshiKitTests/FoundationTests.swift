import Foundation
import Testing

@testable import RoshiKit

@Suite struct JSONValueTests {
    @Test func preservesKeyOrderWhenRoundTripping() throws {
        let text = #"{"z":1,"a":[true,null,"x"],"m":{"b":2.5,"a":-3}}"#
        let value = try JSONValue.parse(text)
        #expect(value.serialized() == text)
        #expect(value["m"]?["b"]?.doubleValue == 2.5)
        #expect(value["a"]?[0]?.boolValue == true)
    }

    @Test func prettyPrintsLikeJSONStringify() throws {
        let value: JSONValue = ["model": "gpt", "messages": [["role": "user"]], "empty": [:]]
        #expect(
            value.prettyPrinted() == """
                {
                  "model": "gpt",
                  "messages": [
                    {
                      "role": "user"
                    }
                  ],
                  "empty": {}
                }
                """)
    }

    @Test func decodesEscapesAndSurrogatePairs() throws {
        let value = try JSONValue.parse(#""a\"b\n\u00e9\ud83d\ude00""#)
        #expect(value.stringValue == "a\"b\né😀")
        #expect(JSONValue.string("a\"b\n").serialized() == #""a\"b\n""#)
    }

    @Test func rejectsInvalidJSON() {
        #expect(throws: JSONParseError.self) { try JSONValue.parse("{\"a\":") }
        #expect(throws: JSONParseError.self) { try JSONValue.parse("[1,]x") }
    }

    @Test func codableRoundTrip() throws {
        let value: JSONValue = ["a": 1, "b": [1.5, "x", nil]]
        let data = try JSONEncoder().encode(value)
        #expect(try JSONDecoder().decode(JSONValue.self, from: data) == value)
    }
}

@Suite struct HeaderTests {
    @Test func mergeIsCaseInsensitiveAndKeepsFirstPosition() {
        let merged = mergeHeaderRecords(["A": "1", "Content-Type": "json"], ["content-type": "text", "B": "2"])
        #expect(
            merged.entries == [
                HistoryHeaderEntry(key: "A", value: "1"),
                HistoryHeaderEntry(key: "content-type", value: "text"),
                HistoryHeaderEntry(key: "B", value: "2"),
            ])
    }

    @Test func responseFieldsAreLowercaseAndSorted() {
        let headers = OrderedHeaders(responseFields: ["X-Request-Id": "1", "Content-Type": "json", "Alt-Svc": "h3"])
        #expect(headers.keys == ["alt-svc", "content-type", "x-request-id"])
        #expect(headers["Content-Type"] == "json")
    }

    @Test func headersToRecordSkipsBlankKeys() {
        let record = headersToRecord([HeaderEntry(key: " X-Id ", value: "1"), HeaderEntry(key: "  ", value: "2")])
        #expect(record.entries == [HistoryHeaderEntry(key: "X-Id", value: "1")])
        #expect(historyEntriesToHeaders([]).count == 1)
    }
}

@Suite struct AdapterSharedTests {
    @Test func buildsAuthHeaders() {
        var provider = ProviderConfig(
            id: "p", name: "X", type: .openAICompatible, baseUrl: "https://x/", auth: ProviderAuth(type: .bearer),
            apiKey: "k", endpoints: ProviderEndpoints(chat: "/chat"))
        #expect(
            buildJsonRequestHeaders(provider, customHeaders: nil, defaultApiKeyHeader: "x-api-key")["Authorization"]
                == "Bearer k")
        provider.auth = ProviderAuth(type: .apiKeyHeader)
        #expect(
            buildJsonRequestHeaders(provider, customHeaders: nil, defaultApiKeyHeader: "x-api-key")["x-api-key"] == "k")
        #expect(joinBaseUrlAndEndpoint(provider.baseUrl, "/chat") == "https://x/chat")
        #expect(appendApiKeyQueryParam("https://x?a=1", apiKey: "a b") == "https://x?a=1&key=a%20b")
    }

    @Test func mergesUsage() {
        let merged = mergeUsage(
            TokenUsage(promptTokens: 10, completionTokens: 0, totalTokens: 10),
            TokenUsage(promptTokens: 0, completionTokens: 5, totalTokens: 5))
        #expect(merged == TokenUsage(promptTokens: 10, completionTokens: 5, totalTokens: 15))
    }

    @Test func parsesDataUri() {
        #expect(extractDataUriBase64("data:image/png;base64,AAA")?.mediaType == "image/png")
        #expect(extractDataUriBase64("nope") == nil)
    }

    @Test func paramSupportCodableMatchesWebShape() throws {
        let json = #"{"supported":"default-only","default":1}"#
        let decoded = try JSONDecoder().decode(ParamSupport.self, from: Data(json.utf8))
        #expect(decoded == .defaultOnly(default: 1))
    }
}
