import RoshiKit
import SwiftUI

/// Renders a reply with the web's compact prose spacing.
struct MarkdownView: View {
    var text: String

    static let lineHeight: CGFloat = 22.286

    var body: some View {
        let blocks = Array(markdownBlocks(text).enumerated())
        VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks, id: \.offset) { index, block in
                MarkdownBlockView(block: block)
                    .padding(.top, spacing(above: index, in: blocks.map(\.element)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Adjacent CSS margins collapse to the larger one, and anything after a heading or rule drops its own.
    private func spacing(above index: Int, in blocks: [MarkdownBlock]) -> CGFloat {
        let block = blocks[index]
        guard index > 0 else { return block.margins.top }
        let previous = blocks[index - 1]
        if block.isListItem, previous.isListItem {
            return block.isOrdered == previous.isOrdered || block.indent > 0 ? 3.714 : 14.857
        }
        switch previous.kind {
        case .heading, .rule: return previous.margins.bottom
        default: return max(previous.margins.bottom, block.margins.top)
        }
    }
}

extension MarkdownBlock {
    fileprivate var isListItem: Bool {
        switch kind {
        case .unorderedItem, .orderedItem: true
        default: false
        }
    }

    fileprivate var isOrdered: Bool {
        if case .orderedItem = kind { return true }
        return false
    }

    fileprivate var margins: (top: CGFloat, bottom: CGFloat) {
        switch kind {
        case .paragraph, .unorderedItem, .orderedItem: (14.857, 14.857)
        case .heading(1): (0, 22.286)
        case .heading(2): (29.714, 14.857)
        case .heading(3): (26, 7.429)
        case .heading: (18.571, 7.429)
        case .code: (18.571, 18.571)
        case .quote: (17.333, 17.333)
        case .rule: (37.143, 37.143)
        case .table: (26, 26)
        case .image: (22.286, 22.286)
        }
    }

    fileprivate var headingStyle: TextStyle {
        switch kind {
        case .heading(1): TextStyle(size: 27.857, lineHeight: 33.429, weight: .heavy, tracking: -0.696)
        case .heading(2): TextStyle(size: 18.571, lineHeight: 26, weight: .bold)
        case .heading(3): TextStyle(size: 16.714, lineHeight: 26, weight: .semibold)
        default: TextStyle(size: 13, lineHeight: 18.571, weight: .semibold)
        }
    }
}

private struct MarkdownBlockView: View {
    var block: MarkdownBlock

    private static let style = TextStyle.body.lineHeight(MarkdownView.lineHeight)

    var body: some View {
        switch block.kind {
        case .heading: InlineMarkdown(text: block.text, style: block.headingStyle, color: Palette.proseHeading)
        case .paragraph: InlineMarkdown(text: block.text, style: Self.style)
        case .unorderedItem:
            listItem { Circle().fill(Palette.proseBullet).frame(width: 5, height: 5).padding(.trailing, 16) }
        case .orderedItem(let number):
            listItem {
                Text(verbatim: "\(number).")
                    .textStyle(Self.style, Palette.proseCounter)
                    .fixedSize()
                    .padding(.trailing, 10)
            }
        case .code: code
        case .quote:
            InlineMarkdown(text: block.text, style: Self.style.medium, color: Palette.proseHeading)
                .italic()
                .padding(.leading, 14.444 + 4)
                .overlay(alignment: .leading) { Palette.proseRule.frame(width: 4) }
        case .rule: Hairline(color: Palette.proseRule)
        case .table: MarkdownTable(text: block.text)
        case .image(let url): MarkdownImage(alt: block.text, url: url)
        }
    }

    private func listItem(@ViewBuilder marker: () -> some View) -> some View {
        HStack(alignment: .top, spacing: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                marker()
            }
            .frame(width: 26, height: MarkdownView.lineHeight)
            InlineMarkdown(text: block.text, style: Self.style)
        }
        .padding(.leading, CGFloat(block.indent) * 26)
    }

    // The web theme colors this text for a dark block, which makes it unreadable on the light one.
    private var code: some View {
        Text(block.text)
            .textStyle(TextStyle.small.mono.lineHeight(18.571), Palette.proseText)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
            .surface(Palette.codeBlockFill, border: Palette.border, radius: Radius.medium)
    }
}

/// Text with bold, italic, code, and links, split around any images on the same line.
private struct InlineMarkdown: View {
    var text: String
    var style: TextStyle
    var color = Palette.proseText

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(markdownInlineSegments(text).enumerated()), id: \.offset) { _, segment in
                switch segment {
                case .text(let value):
                    Text(styled(value))
                        .textStyle(style, color)
                        .tint(Palette.proseHeading)
                        .textSelection(.enabled)
                case .image(let alt, let url): MarkdownImage(alt: alt, url: url)
                }
            }
        }
    }

    private func styled(_ source: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard let parsed = try? AttributedString(markdown: source, options: options) else {
            return AttributedString(source)
        }
        return parsed.runs.reduce(into: AttributedString()) { result, run in
            var part = AttributedString(parsed[run.range])
            let intent = run.inlinePresentationIntent ?? []
            if intent.contains(.code) {
                part = AttributedString("`" + String(parsed[run.range].characters) + "`")
                part.font = TextStyle.small.mono.semibold.font
                part.foregroundColor = Palette.proseHeading
            } else if intent.contains(.stronglyEmphasized) {
                part.font = style.semibold.font
                part.foregroundColor = Palette.proseHeading
            }
            if run.link != nil {
                part.font = style.medium.font
                part.underlineStyle = .single
            }
            result += part
        }
    }
}

private struct MarkdownTable: View {
    var text: String

    private static let style = TextStyle(size: 11.143, lineHeight: 16.714)

    var body: some View {
        let rows = text.split(separator: "\n").map(String.init).filter { !Self.isSeparator($0) }.map(Self.cells)
        Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, cells in
                GridRow {
                    ForEach(Array(cells.enumerated()), id: \.offset) { column, cell in
                        InlineMarkdown(
                            text: cell, style: index == 0 ? Self.style.semibold : Self.style,
                            color: index == 0 ? Palette.proseHeading : Palette.proseText
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, column == 0 ? 0 : 11.143)
                        .padding(.trailing, column == cells.count - 1 ? 0 : 11.143)
                        .padding(.top, index == 0 ? 0 : 7.429)
                        .padding(.bottom, 7.429)
                    }
                }
                if index < rows.count - 1 { Hairline(color: Palette.proseRule) }
            }
        }
    }

    private static func cells(_ row: String) -> [String] {
        var cells = row.split(separator: "|", omittingEmptySubsequences: false).map {
            $0.trimmingCharacters(in: .whitespaces)
        }
        if cells.first == "" { cells.removeFirst() }
        if cells.last == "" { cells.removeLast() }
        return cells
    }

    private static func isSeparator(_ line: String) -> Bool {
        line.contains("-") && line.allSatisfy { "|-: ".contains($0) }
    }
}

private struct MarkdownImage: View {
    var alt: String
    var url: String

    var body: some View {
        if let address = URL(string: url), address.scheme == "https" || address.scheme == "http" {
            AsyncImage(url: address) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFit().frame(maxHeight: 240)
                case .empty: Spinner(size: 16)
                default: fallback
                }
            }
            .accessibilityLabel(alt)
        } else {
            fallback
        }
    }

    private var fallback: some View { Text(alt.isEmpty ? url : alt).textStyle(.body, Palette.mutedForeground) }
}
