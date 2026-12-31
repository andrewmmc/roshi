import Foundation

public enum DiffOp: String, Sendable, Hashable {
    case equal, insert, delete
}

public struct DiffSegment: Sendable, Hashable {
    public var op: DiffOp
    public var value: String

    public init(op: DiffOp, value: String) {
        self.op = op
        self.value = value
    }
}

private let diffTokenPattern = try! NSRegularExpression(pattern: #"\s+|\S+"#)

/// Split text into word + whitespace tokens so the diff preserves spacing.
func tokenizeForDiff(_ text: String) -> [String] {
    if text.isEmpty { return [] }
    let ns = text as NSString
    return diffTokenPattern.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
        ns.substring(with: $0.range)
    }
}

/// Word-level diff between two strings using LCS dynamic programming.
/// Very long inputs fall back to a single delete + insert pair.
public func diffWords(_ a: String, _ b: String) -> [DiffSegment] {
    if a == b { return a.isEmpty ? [] : [DiffSegment(op: .equal, value: a)] }
    if a.isEmpty { return [DiffSegment(op: .insert, value: b)] }
    if b.isEmpty { return [DiffSegment(op: .delete, value: a)] }

    let left = tokenizeForDiff(a)
    let right = tokenizeForDiff(b)
    if left.count * right.count > 1_000_000 {
        return [DiffSegment(op: .delete, value: a), DiffSegment(op: .insert, value: b)]
    }
    return collapseSegments(buildDiff(left, right))
}

private func buildDiff(_ left: [String], _ right: [String]) -> [DiffSegment] {
    let rows = left.count + 1
    let cols = right.count + 1
    var table = [UInt32](repeating: 0, count: rows * cols)
    for i in 1..<rows {
        for j in 1..<cols {
            if left[i - 1] == right[j - 1] {
                table[i * cols + j] = table[(i - 1) * cols + (j - 1)] + 1
            } else {
                table[i * cols + j] = max(table[(i - 1) * cols + j], table[i * cols + (j - 1)])
            }
        }
    }

    var segments: [DiffSegment] = []
    var i = left.count
    var j = right.count
    while i > 0 && j > 0 {
        if left[i - 1] == right[j - 1] {
            segments.append(DiffSegment(op: .equal, value: left[i - 1]))
            i -= 1
            j -= 1
        } else if table[(i - 1) * cols + j] >= table[i * cols + (j - 1)] {
            segments.append(DiffSegment(op: .delete, value: left[i - 1]))
            i -= 1
        } else {
            segments.append(DiffSegment(op: .insert, value: right[j - 1]))
            j -= 1
        }
    }
    while i > 0 {
        segments.append(DiffSegment(op: .delete, value: left[i - 1]))
        i -= 1
    }
    while j > 0 {
        segments.append(DiffSegment(op: .insert, value: right[j - 1]))
        j -= 1
    }
    return segments.reversed()
}

private func collapseSegments(_ segments: [DiffSegment]) -> [DiffSegment] {
    var collapsed: [DiffSegment] = []
    for segment in segments where !segment.value.isEmpty {
        if var last = collapsed.last, last.op == segment.op {
            last.value += segment.value
            collapsed[collapsed.count - 1] = last
        } else {
            collapsed.append(segment)
        }
    }
    return collapsed
}

/// Jaccard token similarity, ignoring pure-whitespace tokens. Returns a value in [0, 1].
public func jaccardSimilarity(_ a: String, _ b: String) -> Double {
    let left = Set(tokenizeForDiff(a).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    let right = Set(tokenizeForDiff(b).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    if left.isEmpty && right.isEmpty { return 1 }
    let intersection = left.intersection(right).count
    let union = left.count + right.count - intersection
    return union == 0 ? 1 : Double(intersection) / Double(union)
}
