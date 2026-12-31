import RoshiKit
import SwiftUI

struct HistoryList: View {
    @Bindable var model: AppModel

    var body: some View {
        let entries = model.history.entries
        let filtered = filterHistoryEntries(entries, filters: model.historyFilters)
        VStack(spacing: 0) {
            SidebarListHeader(model: model) {
                if !entries.isEmpty { compareButton }
            }
            if !entries.isEmpty { searchBar(filtered: filtered.count, total: entries.count) }
            ScrollArea {
                LazyVStack(spacing: 1) {
                    if entries.isEmpty {
                        EmptyState(
                            icon: .history, title: L10n.string("history.empty"),
                            description: L10n.string("history.description"), isCompact: true)
                    } else if filtered.isEmpty {
                        EmptyState(title: L10n.string("history.noMatches"), isCompact: true)
                    }
                    ForEach(filtered) { HistoryRow(model: model, entry: $0) }
                }
                .padding(4)
            }
            if !entries.isEmpty { footer(entries) }
            if model.historyCompareMode, model.historyCompareIds.count == 2 {
                HistoryCompareDrawer(
                    entries: model.historyCompareIds.compactMap { id in entries.first { $0.id == id } },
                    onClose: exitCompareMode)
            }
        }
    }

    private var compareButton: some View {
        IconButton(
            icon: .gitCompare, isActive: model.historyCompareMode,
            tooltip: L10n.string(
                model.historyCompareMode ? "history.exitPromptCompare" : "history.comparePromptDiffs")
        ) {
            if model.historyCompareMode { exitCompareMode() } else { model.historyCompareMode = true }
        }
    }

    private func searchBar(filtered: Int, total: Int) -> some View {
        let isFiltering = !model.historyFilters.isDefault
        return VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 4) {
                SidebarSearchField(
                    placeholder: L10n.string("history.search"), text: $model.historyFilters.searchQuery,
                    focusRequest: model.ui.historySearchFocusGen, accessibilityLabel: L10n.string("history.searchLabel")
                )
                IconButton(
                    icon: .sliders, isActive: isFiltering, showsDot: isFiltering,
                    tooltip: L10n.string("history.filter")
                ) { model.historyFiltersOpen = true }
            }
            if isFiltering {
                Text(
                    L10n.string("history.filtersActive") + " "
                        + L10n.string("history.filterCount", ["filtered": String(filtered), "total": String(total)])
                )
                .textStyle(.caption, Palette.mutedForeground)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Palette.sidebarAccent.opacity(0.7), in: Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private func footer(_ entries: [HistoryEntry]) -> some View {
        HStack(spacing: 4) {
            IconButton(icon: .download, tooltip: L10n.string("history.export")) {
                if let file = try? historyExportFile(entries, providers: model.providers.providers) {
                    model.export(file)
                }
            }
            IconButton(icon: .trash, hoverTint: Palette.destructive, tooltip: L10n.string("history.clear")) {
                model.confirmClearHistory()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .frame(height: 39)
        .hairlineAbove(Palette.sidebarBorder)
    }

    private func exitCompareMode() {
        model.historyCompareMode = false
        model.historyCompareIds = []
    }
}

private struct HistoryRow: View {
    var model: AppModel
    var entry: HistoryEntry

    var body: some View {
        let isCompared = model.historyCompareIds.contains(entry.id)
        SidebarRow(
            isActive: isCompared, menuLabel: L10n.string("history.entryActions"), minMenuWidth: 160, action: select
        ) {
            MenuItem(L10n.string("history.exportAsJson"), icon: .download) {
                if let file = try? historyEntryExportFile(entry, providers: model.providers.providers) {
                    model.export(file)
                }
            }
            MenuSeparator()
            MenuItem(L10n.string("common.delete"), icon: .trash, isDestructive: true) {
                Task { try? await model.history.deleteEntry(entry.id) }
            }
        } content: {
            HStack(spacing: 0) {
                if model.historyCompareMode { checkbox(isCompared) }
                details
            }
        }
        .accessibilityAddTraits(isCompared ? .isSelected : [])
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                LineText(entry.providerName, .caption)
                if !entry.modelId.isEmpty {
                    LineText("/", .caption).opacity(0.4)
                    Text(entry.modelId).textStyle(.caption)
                }
            }
            .foregroundStyle(Palette.mutedForeground)
            Text(historyListPreview(entry).singleLine)
                .textStyle(.body.snug, entry.error == nil ? Palette.foreground.opacity(0.8) : Palette.destructive)
            Text(timing)
                .textStyle(.caption, Palette.mutedForeground.opacity(0.7))
                .help(L10n.formatDateTime(entry.createdAt))
                .padding(.top, 2)
        }
        .lineLimit(1)
        .padding(.trailing, 32)
    }

    private var timing: String {
        let time = formatRelativeTime(entry.createdAt)
        guard let duration = entry.durationMs else { return time }
        return time + " · " + L10n.string("history.duration", ["duration": String(Int(duration))])
    }

    private func checkbox(_ isOn: Bool) -> some View {
        IconView(.check, size: 10)
            .foregroundStyle(isOn ? Palette.primaryForeground : .clear)
            .frame(width: 16, height: 16)
            .surface(
                isOn ? Palette.primary : .clear, border: isOn ? Palette.primary : Palette.border.opacity(0.7),
                radius: 4
            )
            .padding(.trailing, 8)
    }

    private func select() {
        if model.historyCompareMode {
            model.toggleHistoryCompare(entry.id)
        } else {
            model.requestRestoreHistory(entry)
        }
    }
}

/// Word diff between two history prompts, pinned to the bottom of the sidebar.
private struct HistoryCompareDrawer: View {
    var entries: [HistoryEntry]
    var onClose: () -> Void
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        if entries.count == 2 {
            let prompts = entries.map(formatHistoryPrompt)
            VStack(spacing: 0) {
                header(similarity: jaccardSimilarity(prompts[0], prompts[1]))
                ScrollArea {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.string("history.promptDiff"))
                            .textCase(.uppercase)
                            .textStyle(.caption.semibold.tracking(em: 0.05), Palette.mutedForeground)
                        DiffText(segments: diffWords(prompts[0], prompts[1]))
                    }
                    .padding(12)
                    .readingFrame { contentHeight = $0.height }
                }
                .frame(height: min(contentHeight, 288))
            }
            .background(Palette.background)
            .hairlineAbove(Palette.border.opacity(0.7))
        }
    }

    private func header(similarity: Double) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Text(title(entries[0]))
                Text(L10n.string("history.vs")).foregroundStyle(Palette.mutedForeground)
                Text(title(entries[1]))
            }
            .textStyle(.small.medium, Palette.foreground)
            .lineLimit(1)
            Spacer(minLength: 0)
            Text(L10n.string("history.similarity", ["percent": String(format: "%.1f", similarity * 100)]))
                .textStyle(.caption, Palette.mutedForeground)
                .fixedSize()
            IconButton(
                icon: .close, size: 24, iconSize: 12, tint: Palette.foreground,
                tooltip: L10n.string("history.closePromptCompare"), action: onClose)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .hairlineBelow(Palette.border.opacity(0.6))
    }

    private func title(_ entry: HistoryEntry) -> String { "\(entry.providerName) / \(entry.modelId)" }
}

extension AppModel {
    fileprivate func confirmClearHistory() {
        let count = history.entries.count
        windowConfirm = WindowConfirm(
            title: L10n.string("history.deleteAllQuestion"),
            message: L10n.string(
                count == 1 ? "history.deleteWarningSingular" : "history.deleteWarning", ["count": String(count)]),
            confirmTitle: L10n.string("history.deleteAll"),
            onConfirm: { Task { try? await self.history.clearAll() } })
    }
}

extension String {
    /// Collapses line breaks the way HTML does, so a one-line preview does not stop at the first one.
    var singleLine: String { split(whereSeparator: \.isWhitespace).joined(separator: " ") }
}
