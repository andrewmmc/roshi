import Foundation

/// Estimates token count with a BPE-like heuristic: roughly one token per four
/// Latin characters, and one token per CJK character. The web app used the
/// o200k_base encoder; this approximation avoids shipping a multi-megabyte
/// rank table while remaining close enough for the composer badge.
public func estimateTokenCount(messages: [NormalizedMessage], systemPrompt: String) -> Int {
    var chat: [(role: String, content: String)] = []
    if !systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        chat.append(("system", systemPrompt))
    }
    for message in messages {
        if !message.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || message.role != .user {
            chat.append((message.role.rawValue, message.content))
        }
    }
    if chat.isEmpty { return 0 }
    // Per-message framing overhead used by chat tokenizers.
    var total = 3
    for message in chat {
        total += 4 + estimateTokens(in: message.role) + estimateTokens(in: message.content)
    }
    return total
}

public func estimateTokens(in text: String) -> Int {
    if text.isEmpty { return 0 }
    var cjk = 0
    var other = 0
    for scalar in text.unicodeScalars {
        if (0x2E80...0x9FFF).contains(scalar.value) || (0xF900...0xFAFF).contains(scalar.value)
            || (0xFF00...0xFFEF).contains(scalar.value)
        {
            cjk += 1
        } else {
            other += 1
        }
    }
    return cjk + Int(ceil(Double(other) / 4.0))
}
