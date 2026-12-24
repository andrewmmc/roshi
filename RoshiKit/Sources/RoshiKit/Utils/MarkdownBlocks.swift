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

    public init(kind: Kind, text: String) {
        self.kind = kind
        self.text = text
    }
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
            blocks.append(MarkdownBlock(kind: .unorderedItem, text: item))
            index += 1
            continue
        }
        if let item = orderedItem(line) {
            flushParagraph()
            blocks.append(MarkdownBlock(kind: .orderedItem(item.number), text: item.text))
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
    guard trimmed.hasPrefix("!["), let close = trimmed.firstIndex(of: "]") else { return nil }
    let afterAlt = trimmed.index(after: close)
    guard afterAlt < trimmed.endIndex, trimmed[afterAlt] == "(", trimmed.hasSuffix(")") else { return nil }
    let alt = String(trimmed[trimmed.index(trimmed.startIndex, offsetBy: 2)..<close])
    let urlStart = trimmed.index(after: afterAlt)
    let url = String(trimmed[urlStart..<trimmed.index(before: trimmed.endIndex)])
    guard !url.isEmpty, !url.contains(")") else { return nil }
    return (alt, url)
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
