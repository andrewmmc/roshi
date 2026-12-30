import RoshiKit
import SwiftUI

/// Word diff with insertions and deletions tinted.
struct DiffText: View {
    var segments: [DiffSegment]

    var body: some View {
        Text(content)
            .textStyle(.small.mono.relaxed, Palette.foreground)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var content: AttributedString {
        segments.reduce(into: AttributedString()) { result, segment in
            var part = AttributedString(segment.value)
            switch segment.op {
            case .equal: break
            case .insert:
                part.backgroundColor = Palette.insertedFill
                part.foregroundColor = Palette.insertedText
            case .delete:
                part.backgroundColor = Palette.deletedFill
                part.foregroundColor = Palette.deletedText
                part.strikethroughStyle = .single
            }
            result += part
        }
    }
}
