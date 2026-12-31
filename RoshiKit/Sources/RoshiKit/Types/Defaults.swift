import Foundation

public enum Defaults {
    public static let temperature: Double = 1
    public static let maxTokens = 4096
    public static let topP: Double = 1
    public static let topK = 0
    public static let frequencyPenalty: Double = 0
    public static let presencePenalty: Double = 0
    public static let thinkingEnabled = false
    public static let thinkingBudgetTokens = 10240
    public static let effort = "medium"
    public static let reasoningMode = "standard"
    public static let verbosity = "medium"

    public static let temperatureRange: ClosedRange<Double> = 0...2
    public static let topPRange: ClosedRange<Double> = 0...1
    public static let frequencyPenaltyRange: ClosedRange<Double> = 0...2
    public static let presencePenaltyRange: ClosedRange<Double> = 0...2

    /// Wall-clock timeout for non-streaming requests.
    public static let requestTimeout: TimeInterval = 120
    /// Idle timeout between SSE chunks for streaming requests.
    public static let streamIdleTimeout: TimeInterval = 120
}
