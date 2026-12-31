import Foundation

public enum JsonTokenType: String, Sendable, Hashable {
    case string, number, boolean, null, key, punctuation
}

public struct JsonToken: Sendable, Hashable {
    public var type: JsonTokenType
    public var value: String
}

public struct TokenizeJsonResult: Sendable, Hashable {
    public var tokens: [JsonToken]
    public var truncated: Bool
}

public let jsonHighlightMaxChars = 200_000
public let jsonHighlightMaxTokens = 10_000

public func tokenizeJsonWithLimit(_ input: String, maxTokens: Int? = nil) -> TokenizeJsonResult {
    let chars = Array(input)
    var tokens: [JsonToken] = []
    var index = 0
    var expectKey = false

    func isWhitespace(_ c: Character) -> Bool { c == " " || c == "\n" || c == "\r" || c == "\t" }

    func push(_ type: JsonTokenType, _ start: Int, _ end: Int) -> Bool {
        if let maxTokens, tokens.count >= maxTokens { return false }
        tokens.append(JsonToken(type: type, value: String(chars[start..<end])))
        return true
    }

    func readStringEnd(_ start: Int) -> Int {
        var i = start + 1
        while i < chars.count {
            let c = chars[i]
            if c == "\\" {
                i = min(i + 2, chars.count)
                continue
            }
            i += 1
            if c == "\"" { break }
        }
        return i
    }

    func nextNonWhitespace(_ start: Int) -> Character? {
        var i = start
        while i < chars.count {
            if !isWhitespace(chars[i]) { return chars[i] }
            i += 1
        }
        return nil
    }

    while index < chars.count {
        let char = chars[index]
        if isWhitespace(char) {
            var end = index + 1
            while end < chars.count, isWhitespace(chars[end]) { end += 1 }
            if !push(.punctuation, index, end) { return TokenizeJsonResult(tokens: tokens, truncated: true) }
            index = end
            continue
        }
        if char == "\"" {
            let end = readStringEnd(index)
            let isKey = expectKey || nextNonWhitespace(end) == ":"
            if !push(isKey ? .key : .string, index, end) {
                return TokenizeJsonResult(tokens: tokens, truncated: true)
            }
            expectKey = false
            index = end
            continue
        }
        if char == "-" || char.isNumber {
            var end = index
            while end < chars.count {
                let c = chars[end]
                if c.isNumber || c == "-" || c == "+" || c == "." || c == "e" || c == "E" {
                    end += 1
                } else {
                    break
                }
            }
            if !push(.number, index, end) { return TokenizeJsonResult(tokens: tokens, truncated: true) }
            expectKey = false
            index = end
            continue
        }
        let rest = String(chars[index...])
        if rest.hasPrefix("true") || rest.hasPrefix("false") {
            let value = rest.hasPrefix("true") ? "true" : "false"
            if !push(.boolean, index, index + value.count) {
                return TokenizeJsonResult(tokens: tokens, truncated: true)
            }
            expectKey = false
            index += value.count
            continue
        }
        if rest.hasPrefix("null") {
            if !push(.null, index, index + 4) { return TokenizeJsonResult(tokens: tokens, truncated: true) }
            expectKey = false
            index += 4
            continue
        }
        if char == "{" || char == "[" {
            if !push(.punctuation, index, index + 1) { return TokenizeJsonResult(tokens: tokens, truncated: true) }
            expectKey = char == "{"
            index += 1
            continue
        }
        if char == "}" || char == "]" || char == "," || char == ":" {
            if !push(.punctuation, index, index + 1) { return TokenizeJsonResult(tokens: tokens, truncated: true) }
            expectKey = char == ","
            index += 1
            continue
        }
        if !push(.punctuation, index, index + 1) { return TokenizeJsonResult(tokens: tokens, truncated: true) }
        expectKey = false
        index += 1
    }
    return TokenizeJsonResult(tokens: tokens, truncated: false)
}

public func tokenizeJson(_ input: String) -> [JsonToken] {
    tokenizeJsonWithLimit(input).tokens
}
