import Foundation

public enum HistoryStatusFilter: String, CaseIterable, Sendable, Hashable {
    case all, success, error
}

public enum HistoryStatusCodeClassFilter: String, CaseIterable, Sendable, Hashable {
    case all, xx2 = "2xx", xx3 = "3xx", xx4 = "4xx", xx5 = "5xx", none
}

public enum HistoryDateRangeFilter: String, CaseIterable, Sendable, Hashable {
    case all, today, last7Days = "7d", last30Days = "30d"
}

public struct HistoryFilters: Sendable, Hashable {
    public var searchQuery: String
    public var status: HistoryStatusFilter
    public var providerId: String
    public var modelId: String
    public var statusCodeClass: HistoryStatusCodeClassFilter
    public var dateRange: HistoryDateRangeFilter
    public var collectionId: String
    public var savedRequestId: String

    public init(
        searchQuery: String = "", status: HistoryStatusFilter = .all, providerId: String = "all",
        modelId: String = "all", statusCodeClass: HistoryStatusCodeClassFilter = .all,
        dateRange: HistoryDateRangeFilter = .all, collectionId: String = "all", savedRequestId: String = "all"
    ) {
        self.searchQuery = searchQuery
        self.status = status
        self.providerId = providerId
        self.modelId = modelId
        self.statusCodeClass = statusCodeClass
        self.dateRange = dateRange
        self.collectionId = collectionId
        self.savedRequestId = savedRequestId
    }

    public static let `default` = HistoryFilters()

    public var isDefault: Bool { self == .default }
}

public struct HistoryProviderOption: Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
}

private func entrySearchText(_ entry: HistoryEntry) -> String {
    var parts: [String?] = [
        entry.providerName, entry.modelId, entry.request.systemPrompt, entry.requestUrl,
        entry.statusCode.map(String.init), entry.error, entry.response?.content,
    ]
    parts += entry.request.messages.map(\.content)
    parts += (entry.requestHeaders?.keys ?? [])
    parts += (entry.customHeaders ?? []).map(\.key)
    return parts.map { ($0 ?? "").lowercased() }.joined(separator: "\n")
}

private func dateCutoff(_ range: HistoryDateRangeFilter, now: Date) -> Date? {
    let calendar = Calendar.current
    switch range {
    case .all: return nil
    case .today: return calendar.startOfDay(for: now)
    case .last7Days: return calendar.date(byAdding: .day, value: -7, to: now)
    case .last30Days: return calendar.date(byAdding: .day, value: -30, to: now)
    }
}

public func buildHistoryProviderOptions(_ entries: [HistoryEntry]) -> [HistoryProviderOption] {
    var providers: [String: String] = [:]
    var order: [String] = []
    for entry in entries {
        if providers[entry.providerId] == nil { order.append(entry.providerId) }
        providers[entry.providerId] = entry.providerName
    }
    return order.map { HistoryProviderOption(id: $0, name: providers[$0]!) }
        .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
}

public func buildHistoryModelOptions(_ entries: [HistoryEntry]) -> [String] {
    Set(entries.map(\.modelId).filter { !$0.isEmpty }).sorted()
}

public func filterHistoryEntries(
    _ entries: [HistoryEntry], filters: HistoryFilters, now: Date = Date()
) -> [HistoryEntry] {
    let query = filters.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let cutoff = dateCutoff(filters.dateRange, now: now)
    return entries.filter { entry in
        switch filters.status {
        case .all: break
        case .error: if entry.error == nil { return false }
        case .success: if entry.error != nil { return false }
        }
        switch filters.statusCodeClass {
        case .all: break
        case .none: if entry.statusCode != nil { return false }
        default:
            guard let code = entry.statusCode else { return false }
            let digit = Int(String(filters.statusCodeClass.rawValue.prefix(1))) ?? 0
            if code / 100 != digit { return false }
        }
        if filters.providerId != "all", entry.providerId != filters.providerId { return false }
        if filters.modelId != "all", entry.modelId != filters.modelId { return false }
        if filters.collectionId != "all", entry.collectionId != filters.collectionId { return false }
        if filters.savedRequestId != "all", entry.savedRequestId != filters.savedRequestId { return false }
        if let cutoff, entry.createdAt < cutoff { return false }
        if !query.isEmpty, !entrySearchText(entry).contains(query) { return false }
        return true
    }
}
