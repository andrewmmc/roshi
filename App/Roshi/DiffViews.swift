import RoshiKit
import SwiftUI

struct DiffTextView: View {
    var segments: [DiffSegment]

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
                part.backgroundColor = Color.green.opacity(0.18)
                part.foregroundColor = .green
            case .delete:
                part.backgroundColor = Color.red.opacity(0.18)
                part.foregroundColor = .red
                part.strikethroughStyle = .single
            }
            result += part
        }
        return result
    }
}

struct JsonHighlightView: View {
    var json: String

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
                .foregroundStyle(.secondary)
            Text(json).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
        }
    }

    private func highlighted(_ tokens: [JsonToken]) -> AttributedString {
        var result = AttributedString()
        for token in tokens {
            var part = AttributedString(token.value)
            switch token.type {
            case .key: part.foregroundColor = .blue
            case .string: part.foregroundColor = .green
            case .number: part.foregroundColor = .orange
            case .boolean, .null: part.foregroundColor = .purple
            case .punctuation: part.foregroundColor = .secondary
            }
            result += part
        }
        return result
    }
}
