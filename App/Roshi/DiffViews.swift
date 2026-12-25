import RoshiKit
import SwiftUI

struct DiffTextView: View {
    var segments: [DiffSegment]
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(attributed)
            .font(.system(.caption, design: .monospaced))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        for segment in segments {
            var part = AttributedString(segment.value)
            switch segment.op {
            case .equal:
                break
            case .insert:
                part.backgroundColor = RoshiTheme.diffInsertFill(colorScheme)
                part.foregroundColor = RoshiTheme.diffInsert(colorScheme)
            case .delete:
                part.backgroundColor = RoshiTheme.diffDeleteFill(colorScheme)
                part.foregroundColor = RoshiTheme.diffDelete(colorScheme)
                part.strikethroughStyle = .single
            }
            result += part
        }
        return result
    }
}

struct JsonHighlightView: View {
    var json: String
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if json.count > jsonHighlightMaxChars {
            plainJSON
        } else {
            let tokenization = tokenizeJsonWithLimit(json, maxTokens: jsonHighlightMaxTokens)
            if tokenization.truncated {
                plainJSON
            } else {
                Text(highlighted(tokenization.tokens))
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
    }

    private var plainJSON: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.string("common.highlightingDisabled"))
                .font(.caption)
                .roshiMuted()
            Text(json).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
        }
    }

    private func highlighted(_ tokens: [JsonToken]) -> AttributedString {
        var result = AttributedString()
        for token in tokens {
            var part = AttributedString(token.value)
            switch token.type {
            case .key: part.foregroundColor = RoshiTheme.jsonKey(colorScheme)
            case .string: part.foregroundColor = RoshiTheme.jsonString(colorScheme)
            case .number: part.foregroundColor = RoshiTheme.jsonNumber(colorScheme)
            case .boolean, .null: part.foregroundColor = RoshiTheme.jsonLiteral(colorScheme)
            case .punctuation: part.foregroundColor = RoshiTheme.mutedForeground(colorScheme)
            }
            result += part
        }
        return result
    }
}
