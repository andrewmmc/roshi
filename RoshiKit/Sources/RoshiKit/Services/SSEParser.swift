import Foundation

/// Incremental Server-Sent Events parser. Yields the `data` payload of each
/// dispatched event, matching `eventsource-parser` for the fields providers use.
public struct SSEParser: Sendable {
    private var buffer = ""
    private var dataLines: [String] = []

    public init() {}

    /// Feed a decoded text chunk. Returns data payloads for events completed by this chunk.
    public mutating func push(_ chunk: String) -> [String] {
        buffer += chunk
        var events: [String] = []
        while let newline = buffer.unicodeScalars.firstIndex(where: { $0 == "\n" || $0 == "\r" }) {
            let line = String(buffer.unicodeScalars[..<newline])
            var next = buffer.unicodeScalars.index(after: newline)
            if buffer.unicodeScalars[newline] == "\r", next < buffer.unicodeScalars.endIndex,
                buffer.unicodeScalars[next] == "\n"
            {
                next = buffer.unicodeScalars.index(after: next)
            }
            buffer = String(buffer.unicodeScalars[next...])
            if let event = consume(line: line) { events.append(event) }
        }
        return events
    }

    /// Flush a trailing line that was not terminated.
    public mutating func finish() -> [String] {
        var events: [String] = []
        if !buffer.isEmpty {
            let line = buffer
            buffer = ""
            if let event = consume(line: line) { events.append(event) }
        }
        if let event = dispatch() { events.append(event) }
        return events
    }

    private mutating func consume(line: String) -> String? {
        if line.isEmpty { return dispatch() }
        if line.hasPrefix(":") { return nil }
        let field: String
        let value: String
        if let colon = line.firstIndex(of: ":") {
            field = String(line[..<colon])
            var rest = String(line[line.index(after: colon)...])
            if rest.hasPrefix(" ") { rest.removeFirst() }
            value = rest
        } else {
            field = line
            value = ""
        }
        if field == "data" { dataLines.append(value) }
        return nil
    }

    private mutating func dispatch() -> String? {
        guard !dataLines.isEmpty else { return nil }
        let data = dataLines.joined(separator: "\n")
        dataLines = []
        return data
    }
}
