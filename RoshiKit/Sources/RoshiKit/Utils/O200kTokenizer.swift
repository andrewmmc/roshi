import Foundation

/// o200k_base BPE used by `gpt-tokenizer` `encodeChat(..., "gpt-4o")`.
enum O200kTokenizer {
    private static let imStart = 200_003
    private static let imEnd = 200_004
    private static let imSep = 200_005

    // ICU accepts `\r` and `\n` inside character classes. Swift Regex does not
    // treat those escapes the same way, so the splitter stays on NSRegularExpression.
    private static let splitPattern =
        #"[^\r\n\p{L}\p{N}]?[\p{Lu}\p{Lt}\p{Lm}\p{Lo}\p{M}]*[\p{Ll}\p{Lm}\p{Lo}\p{M}]+(?:'(?:[sSſ]|[dD]|[mM]|[tT]|[lL][lL]|[vV][eE]|[rR][eE]))?|[^\r\n\p{L}\p{N}]?[\p{Lu}\p{Lt}\p{Lm}\p{Lo}\p{M}]+[\p{Ll}\p{Lm}\p{Lo}\p{M}]*(?:'(?:[sSſ]|[dD]|[mM]|[tT]|[lL][lL]|[vV][eE]|[rR][eE]))?|\p{N}{1,3}| ?[^\p{White_Space}\p{L}\p{N}]+[\r\n/]*|\p{White_Space}*[\r\n]+|\p{White_Space}+(?!\P{White_Space})|\p{White_Space}+"#

    private static let splitRegex: NSRegularExpression = {
        // The pattern is a fixed copy of the o200k splitter.
        try! NSRegularExpression(pattern: splitPattern)
    }()

    private static let ranks: [Data: Int] = loadRanks()

    static func chatTokenCount(messages: [(role: String, content: String)]) -> Int {
        var total = 0
        for message in messages {
            total += 1
            total += encode(message.role).count
            total += 1
            total += encode(message.content).count
            total += 1
        }
        total += 1
        total += encode("assistant").count
        total += 1
        return total
    }

    static func encode(_ text: String) -> [Int] {
        if text.isEmpty { return [] }
        var tokens: [Int] = []
        let ns = text as NSString
        let matches = splitRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        var cursor = 0
        for match in matches {
            if match.range.location > cursor {
                let gap = NSRange(location: cursor, length: match.range.location - cursor)
                tokens.append(contentsOf: encodePiece(ns.substring(with: gap)))
            }
            tokens.append(contentsOf: encodePiece(ns.substring(with: match.range)))
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length {
            tokens.append(contentsOf: encodePiece(ns.substring(from: cursor)))
        }
        return tokens
    }

    private static func encodePiece(_ piece: String) -> [Int] {
        let bytes = Data(piece.utf8)
        if let rank = ranks[bytes] { return [rank] }
        return bytePairMerge(bytes)
    }

    private static func bytePairMerge(_ piece: Data) -> [Int] {
        let bytes = [UInt8](piece)
        let length = bytes.count
        if length == 0 { return [] }
        if length == 1 {
            return [rank(of: bytes) ?? 0]
        }

        var next = Array(0...length).map { $0 + 1 }
        var previous = Array(0...length).map { $0 - 1 }
        var pairRanks = Array(repeating: Int.max, count: length + 1)
        var live = Array(repeating: true, count: length + 1)
        var heap = MergeHeap()

        func pairRank(_ start: Int) -> Int {
            let middle = next[start]
            if middle >= length { return Int.max }
            return rank(of: Array(bytes[start..<next[middle]])) ?? Int.max
        }

        for index in 0..<(length - 1) {
            pairRanks[index] = pairRank(index)
            if pairRanks[index] != Int.max {
                heap.push(rank: pairRanks[index], start: index)
            }
        }

        while let entry = heap.pop() {
            if !live[entry.start] || pairRanks[entry.start] != entry.rank { continue }
            let merged = next[entry.start]
            live[merged] = false
            next[entry.start] = next[merged]
            previous[next[merged]] = entry.start

            pairRanks[entry.start] = pairRank(entry.start)
            if pairRanks[entry.start] != Int.max {
                heap.push(rank: pairRanks[entry.start], start: entry.start)
            }

            let before = previous[entry.start]
            if before >= 0 {
                pairRanks[before] = pairRank(before)
                if pairRanks[before] != Int.max {
                    heap.push(rank: pairRanks[before], start: before)
                }
            }
        }

        var tokens: [Int] = []
        var index = 0
        while index < length {
            tokens.append(rank(of: Array(bytes[index..<next[index]])) ?? 0)
            index = next[index]
        }
        return tokens
    }

    private static func rank(of bytes: [UInt8]) -> Int? {
        ranks[Data(bytes)]
    }

    private static func loadRanks() -> [Data: Int] {
        guard let url = rankURL(), let text = try? String(contentsOf: url, encoding: .utf8) else {
            return [:]
        }
        var ranks: [Data: Int] = [:]
        ranks.reserveCapacity(200_000)
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let parts = line.split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let rank = Int(parts[1]), let bytes = Data(base64Encoded: String(parts[0]))
            else { continue }
            ranks[bytes] = rank
        }
        return ranks
    }

    private static func rankURL() -> URL? {
        if let url = Bundle.module.url(forResource: "o200k_base", withExtension: "tiktoken") { return url }
        let roots = [Bundle.module.resourceURL, Bundle.module.bundleURL].compactMap { $0 }
        for root in roots {
            for relative in ["o200k_base.tiktoken", "Contents/Resources/o200k_base.tiktoken"] {
                let url = root.appendingPathComponent(relative)
                if FileManager.default.fileExists(atPath: url.path) { return url }
            }
        }
        return nil
    }
}

private struct MergeHeap {
    private var ranks: [Int] = []
    private var starts: [Int] = []

    mutating func push(rank: Int, start: Int) {
        ranks.append(rank)
        starts.append(start)
        var index = ranks.count - 1
        while index > 0 {
            let parent = (index - 1) / 2
            if !isLower(index, parent) { break }
            swap(index, parent)
            index = parent
        }
    }

    mutating func pop() -> (rank: Int, start: Int)? {
        guard !ranks.isEmpty else { return nil }
        let result = (ranks[0], starts[0])
        let lastRank = ranks.removeLast()
        let lastStart = starts.removeLast()
        if !ranks.isEmpty {
            ranks[0] = lastRank
            starts[0] = lastStart
            var index = 0
            while true {
                let left = index * 2 + 1
                let right = left + 1
                var lowest = index
                if left < ranks.count && isLower(left, lowest) { lowest = left }
                if right < ranks.count && isLower(right, lowest) { lowest = right }
                if lowest == index { break }
                swap(index, lowest)
                index = lowest
            }
        }
        return result
    }

    private func isLower(_ left: Int, _ right: Int) -> Bool {
        if ranks[left] != ranks[right] { return ranks[left] < ranks[right] }
        return starts[left] < starts[right]
    }

    private mutating func swap(_ left: Int, _ right: Int) {
        ranks.swapAt(left, right)
        starts.swapAt(left, right)
    }
}
