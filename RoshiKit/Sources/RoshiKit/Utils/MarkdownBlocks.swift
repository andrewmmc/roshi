import Foundation

public struct MarkdownBlock: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case heading(Int)
        case paragraph
        case unorderedItem
        case orderedItem(Int)
        case code
        case quote
        case rule
        case table
        case image(url: String)
    }

    public var kind: Kind
    public var text: String
    /// Nesting depth for list items. Two leading spaces, or one tab, add one level.
    public var indent: Int

    public init(kind: Kind, text: String, indent: Int = 0) {
        self.kind = kind
        self.text = text
        self.indent = indent
    }
}

public enum MarkdownInline: Equatable, Sendable {
    case text(String)
    case image(alt: String, url: String)
}

/// Splits paragraph text so an image that shares a line with other words can still be rendered.
public func markdownInlineSegments(_ text: String) -> [MarkdownInline] {
    var segments: [MarkdownInline] = []
    var index = text.startIndex
    var textStart = index
    while index < text.endIndex {
        if text[index] == "!", let image = markdownImage(in: text, at: index) {
            if textStart < index {
                segments.append(.text(String(text[textStart..<index])))
            }
            segments.append(.image(alt: image.alt, url: image.url))
            index = image.end
            textStart = index
            continue
        }
        index = text.index(after: index)
    }
    if textStart < text.endIndex {
        segments.append(.text(String(text[textStart...])))
    }
    if segments.isEmpty { segments.append(.text(text)) }
    return segments
}

/// Splits assistant markdown into blocks so headings, lists, quotes, tables, and code stay separate when rendered.
public func markdownBlocks(_ source: String) -> [MarkdownBlock] {
    let normalized = source.replacingOccurrences(of: "\r\n", with: "\n")
    let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    var blocks: [MarkdownBlock] = []
    var paragraph: [String] = []
    var index = 0

    func flushParagraph() {
        let text = paragraph.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        paragraph.removeAll()
        if !text.isEmpty { blocks.append(MarkdownBlock(kind: .paragraph, text: text)) }
    }

    while index < lines.count {
        let line = lines[index]
        if let fence = fenceMarker(line) {
            flushParagraph()
            index += 1
            var code: [String] = []
            while index < lines.count, fenceMarker(lines[index]) != fence {
                code.append(lines[index])
                index += 1
            }
            if index < lines.count { index += 1 }
            blocks.append(MarkdownBlock(kind: .code, text: code.joined(separator: "\n")))
            continue
        }
        if line.trimmingCharacters(in: .whitespaces).isEmpty {
            flushParagraph()
            index += 1
            continue
        }
        if let heading = heading(line) {
            flushParagraph()
            blocks.append(MarkdownBlock(kind: .heading(heading.level), text: heading.text))
            index += 1
            continue
        }
        if let item = unorderedItem(line) {
            flushParagraph()
            blocks.append(MarkdownBlock(kind: .unorderedItem, text: item, indent: listIndent(line)))
            index += 1
            continue
        }
        if let item = orderedItem(line) {
            flushParagraph()
            blocks.append(
                MarkdownBlock(kind: .orderedItem(item.number), text: item.text, indent: listIndent(line)))
            index += 1
            continue
        }
        if isHorizontalRule(line) {
            flushParagraph()
            blocks.append(MarkdownBlock(kind: .rule, text: ""))
            index += 1
            continue
        }
        if let quote = blockQuote(line) {
            flushParagraph()
            var quoted = [quote]
            index += 1
            while index < lines.count, let next = blockQuote(lines[index]) {
                quoted.append(next)
                index += 1
            }
            blocks.append(MarkdownBlock(kind: .quote, text: quoted.joined(separator: "\n")))
            continue
        }
        if let image = markdownImage(line) {
            flushParagraph()
            blocks.append(MarkdownBlock(kind: .image(url: image.url), text: image.alt))
            index += 1
            continue
        }
        if let table = markdownTable(lines, start: index) {
            flushParagraph()
            blocks.append(MarkdownBlock(kind: .table, text: table.text))
            index = table.next
            continue
        }
        paragraph.append(line)
        index += 1
    }
    flushParagraph()
    return blocks
}

private func fenceMarker(_ line: String) -> String? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    if trimmed.hasPrefix("```") { return "```" }
    if trimmed.hasPrefix("~~~") { return "~~~" }
    return nil
}

private func heading(_ line: String) -> (level: Int, text: String)? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    var level = 0
    for character in trimmed {
        if character == "#" { level += 1 } else { break }
    }
    guard (1...6).contains(level) else { return nil }
    let rest = trimmed.dropFirst(level)
    guard rest.first == " " || rest.first == "\t" else { return nil }
    let text = rest.trimmingCharacters(in: .whitespaces)
    guard !text.isEmpty else { return nil }
    return (level, text)
}

private func listIndent(_ line: String) -> Int {
    var width = 0
    for character in line {
        if character == " " {
            width += 1
        } else if character == "\t" {
            width += 4
        } else {
            break
        }
    }
    return width / 2
}

private func unorderedItem(_ line: String) -> String? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.count >= 2 else { return nil }
    let marker = trimmed.first
    guard marker == "-" || marker == "*" || marker == "+" else { return nil }
    let rest = trimmed.dropFirst()
    guard rest.first == " " || rest.first == "\t" else { return nil }
    return rest.trimmingCharacters(in: .whitespaces)
}

private func orderedItem(_ line: String) -> (number: Int, text: String)? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    var digits = ""
    var remainder = Substring(trimmed)
    while let character = remainder.first, character.isNumber {
        digits.append(character)
        remainder = remainder.dropFirst()
    }
    guard let number = Int(digits), let marker = remainder.first, marker == "." || marker == ")" else {
        return nil
    }
    remainder = remainder.dropFirst()
    guard remainder.first == " " || remainder.first == "\t" else { return nil }
    let text = remainder.trimmingCharacters(in: .whitespaces)
    guard !text.isEmpty else { return nil }
    return (number, text)
}

private func isHorizontalRule(_ line: String) -> Bool {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.count >= 3 else { return false }
    let marks = Set(trimmed)
    guard marks.count == 1, let mark = marks.first else { return false }
    return mark == "-" || mark == "*" || mark == "_"
}

private func blockQuote(_ line: String) -> String? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.hasPrefix(">") else { return nil }
    var rest = trimmed.dropFirst()
    if rest.first == " " { rest = rest.dropFirst() }
    return String(rest)
}

private func markdownImage(_ line: String) -> (alt: String, url: String)? {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard let image = markdownImage(in: trimmed, at: trimmed.startIndex), image.end == trimmed.endIndex else {
        return nil
    }
    return (image.alt, image.url)
}

private func markdownImage(in text: String, at start: String.Index) -> (alt: String, url: String, end: String.Index)? {
    guard text[start] == "!" else { return nil }
    let marker = text.index(after: start)
    guard marker < text.endIndex, text[marker] == "[" else { return nil }
    guard let close = text[marker...].firstIndex(of: "]") else { return nil }
    let afterAlt = text.index(after: close)
    guard afterAlt < text.endIndex, text[afterAlt] == "(" else { return nil }
    let urlStart = text.index(after: afterAlt)
    guard let closeParen = text[urlStart...].firstIndex(of: ")") else { return nil }
    let alt = String(text[text.index(after: marker)..<close])
    let url = String(text[urlStart..<closeParen])
    guard !url.isEmpty else { return nil }
    return (alt, url, text.index(after: closeParen))
}

private func markdownTable(_ lines: [String], start: Int) -> (text: String, next: Int)? {
    guard start + 1 < lines.count, isTableRow(lines[start]), isTableSeparator(lines[start + 1]) else { return nil }
    var rows = [lines[start], lines[start + 1]]
    var index = start + 2
    while index < lines.count, isTableRow(lines[index]) {
        rows.append(lines[index])
        index += 1
    }
    return (rows.joined(separator: "\n"), index)
}

private func isTableRow(_ line: String) -> Bool {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    return trimmed.contains("|") && !trimmed.hasPrefix("```")
}

private func isTableSeparator(_ line: String) -> Bool {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.contains("-"), trimmed.contains("|") else { return false }
    return trimmed.allSatisfy { $0 == "|" || $0 == "-" || $0 == ":" || $0 == " " }
}
