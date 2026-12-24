import Foundation

public struct CompatibilitySummaryItem: Sendable, Hashable {
    public var labelKey: String
    public var valueKey: String?
    public var value: String?
    public var supported: Bool

    public init(labelKey: String, valueKey: String?, value: String?, supported: Bool) {
        self.labelKey = labelKey
        self.valueKey = valueKey
        self.value = value
        self.supported = supported
    }
}

public func buildModelCompatibilitySummary(_ capabilities: ModelCapabilities?) -> [CompatibilitySummaryItem] {
    guard let capabilities else {
        return [
            CompatibilitySummaryItem(
                labelKey: "request.paramLabelStream", valueKey: "common.unknown", value: nil, supported: true),
            CompatibilitySummaryItem(
                labelKey: "request.paramLabelImages", valueKey: "common.unknown", value: nil, supported: true),
            CompatibilitySummaryItem(
                labelKey: "request.thinking", valueKey: "common.unknown", value: nil, supported: true),
            CompatibilitySummaryItem(
                labelKey: "request.paramLabelContext", valueKey: "common.unknown", value: nil, supported: true),
            CompatibilitySummaryItem(
                labelKey: "request.paramLabelMaxOutput", valueKey: "common.unknown", value: nil, supported: true),
        ]
    }

    let supportsImages = capabilities.inputModalities.contains(.image)
    let supportsThinking = capabilities.params.thinking != nil || capabilities.params.effort != nil
    return [
        CompatibilitySummaryItem(
            labelKey: "request.paramLabelStream",
            valueKey: capabilities.streaming ? "request.supported" : "request.notSupported", value: nil,
            supported: capabilities.streaming),
        CompatibilitySummaryItem(
            labelKey: "request.paramLabelImages",
            valueKey: supportsImages ? "request.supported" : "request.notSupported", value: nil,
            supported: supportsImages),
        CompatibilitySummaryItem(
            labelKey: "request.thinking",
            valueKey: supportsThinking ? "request.supported" : "request.notSupported", value: nil,
            supported: supportsThinking),
        CompatibilitySummaryItem(
            labelKey: "request.paramLabelContext", valueKey: nil,
            value: capabilities.tokenLimits?.context.map(formatTokenLimit), supported: true),
        CompatibilitySummaryItem(
            labelKey: "request.paramLabelMaxOutput", valueKey: nil,
            value: capabilities.tokenLimits?.output.map(formatTokenLimit), supported: true),
    ]
}

private func formatTokenLimit(_ value: Int) -> String {
    value.formatted(.number.grouping(.automatic))
}
