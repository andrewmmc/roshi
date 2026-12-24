import RoshiKit
import SwiftUI

struct SidebarView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $model.ui.sidebarSection) {
                Text(L10n.string("navigation.history")).tag(SidebarSection.history)
                Text(L10n.string("navigation.collections")).tag(SidebarSection.collections)
                Text(L10n.string("navigation.eval")).tag(SidebarSection.evals)
            }
            .pickerStyle(.segmented)
            .padding(8)

            switch model.ui.sidebarSection {
            case .history: history
            case .collections: collections
            case .evals: evals
            }
        }
        .navigationSplitViewColumnWidth(min: 220, ideal: 260)
    }

    private var history: some View {
        VStack {
            TextField(L10n.string("history.search"), text: $model.historyFilters.searchQuery)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 8)
            Picker(L10n.string("history.filter"), selection: $model.historyFilters.status) {
                Text(L10n.string("history.filter")).tag(HistoryStatusFilter.all)
                Text(L10n.string("response.complete")).tag(HistoryStatusFilter.success)
                Text(L10n.string("response.error")).tag(HistoryStatusFilter.error)
            }
            .padding(.horizontal, 8)
            List(filterHistoryEntries(model.history.entries, filters: model.historyFilters)) { entry in
                Button {
                    model.restoreHistory(entry)
                } label: {
                    VStack(alignment: .leading) {
                        Text(entry.modelId).font(.headline)
                        Text(historyPrompt(entry)).lineLimit(2).foregroundStyle(.secondary)
                        Text(entry.createdAt, style: .relative).font(.caption2)
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(L10n.string("history.exportAsJson")) {
                        if let file = try? historyEntryExportFile(entry, providers: model.providers.providers) {
                            model.export(file)
                        }
                    }
                    Button(L10n.string("common.delete"), role: .destructive) {
                        Task { try? await model.history.deleteEntry(entry.id) }
                    }
                }
            }
            HStack {
                Button(L10n.string("history.export")) {
                    if let file = try? historyExportFile(model.history.entries, providers: model.providers.providers) {
                        model.export(file)
                    }
                }
                Button(L10n.string("history.clear")) {
                    Task { try? await model.history.clearAll() }
                }
            }
            .padding(8)
        }
    }

    private var collections: some View {
        List {
            Button(L10n.string("collections.folderCreated")) {
                Task { _ = try? await model.collections.addCollection(name: L10n.string("navigation.collections")) }
            }
            ForEach(model.collections.collections) { collection in
                Section(collection.name) {
                    ForEach(model.collections.savedRequests(in: collection.id)) { saved in
                        Button(saved.name) { model.loadSavedRequest(saved) }
                            .contextMenu {
                                Button(L10n.string("common.delete"), role: .destructive) {
                                    Task { try? await model.collections.deleteSavedRequest(saved.id) }
                                }
                            }
                    }
                }
                .contextMenu {
                    Button(L10n.string("common.delete"), role: .destructive) {
                        Task { _ = try? await model.collections.deleteCollection(collection.id) }
                    }
                }
            }
            Section(L10n.string("collections.ungrouped")) {
                ForEach(model.collections.savedRequests(in: nil)) { saved in
                    Button(saved.name) { model.loadSavedRequest(saved) }
                }
            }
        }
    }

    private var evals: some View {
        List(model.evalRuns.records) { record in
            VStack(alignment: .leading) {
                Text(record.name ?? L10n.string("eval.untitledRun"))
                Text(record.createdAt, style: .date).font(.caption).foregroundStyle(.secondary)
            }
            .contextMenu {
                Button(L10n.string("eval.exportRunJson")) {
                    if let file = try? evalRunJSONExportFile(record, providers: model.providers.providers) {
                        model.export(file)
                    }
                }
                Button(L10n.string("eval.exportMetricsCsv")) {
                    if let file = try? evalRunCSVExportFile(record, providers: model.providers.providers) {
                        model.export(file)
                    }
                }
                Button(L10n.string("common.delete"), role: .destructive) {
                    Task { try? await model.evalRuns.remove(record.id) }
                }
            }
        }
    }
}

func historyPrompt(_ entry: HistoryEntry) -> String {
    entry.request.messages.first { $0.role == .user }?.content ?? entry.modelId
}
