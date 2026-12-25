import Foundation

public struct MarkdownBlock: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case heading(Int)
        case paragraph
        case unorderedItem
        case orderedItem(Int)
        case code
    }

    public var kind: Kind
    public var text: String

    public init(kind: Kind, text: String) {
        self.kind = kind
        self.text = text
    }
}

/// Splits assistant markdown into blocks so headings, lists, and code stay separate when rendered.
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
