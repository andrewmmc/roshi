import Foundation

/// Estimates token count with the same o200k_base chat encoding the web app
/// uses: `gpt-tokenizer` `encodeChat(..., "gpt-4o")`.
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
    return O200kTokenizer.chatTokenCount(messages: chat)
}

public func estimateTokens(in text: String) -> Int {
    O200kTokenizer.encode(text).count
}
