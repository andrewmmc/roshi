import RoshiKit
import SwiftUI

private enum PendingDelete: Equatable {
    case collection(id: String, name: String)
    case savedRequest(id: String, name: String)
    case evalFolder(id: String, name: String)
    case evalRun(id: String, name: String)
}

struct SidebarView: View {
    @Bindable var model: AppModel
    @State private var confirmClearHistory = false
    @State private var pendingDelete: PendingDelete?
    @State private var confirmDelete = false
    @State private var collapsedFolders: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            if model.ui.mainView == .eval {
                evals
            } else {
                HStack {
                    Picker("", selection: $model.ui.sidebarSection) {
                        Text(L10n.string("navigation.history")).tag(SidebarSection.history)
                        Text(L10n.string("navigation.collections")).tag(SidebarSection.collections)
                    }
                    .pickerStyle(.segmented)
                    Button {
                        model.requestNewRequest()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .help(L10n.string("navigation.newRequest"))
                    .accessibilityLabel(L10n.string("navigation.newRequest"))
                }
                .padding(8)

                switch model.ui.sidebarSection {
                case .collections: collections
                case .history, .evals: history
                }
            }
        }
        .navigationSplitViewColumnWidth(min: 180, ideal: 240)
        .confirmationDialog(deleteTitle, isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L10n.string("common.delete"), role: .destructive) {
                let pending = pendingDelete
                pendingDelete = nil
                Task { await performDelete(pending) }
            }
            Button(L10n.string("common.cancel"), role: .cancel) { pendingDelete = nil }
        } message: {
            Text(deleteMessage)
        }
        .confirmationDialog(
            L10n.string("history.deleteAllQuestion"), isPresented: $confirmClearHistory, titleVisibility: .visible
        ) {
            Button(L10n.string("history.deleteAll"), role: .destructive) {
                Task { try? await model.history.clearAll() }
            }
            Button(L10n.string("common.cancel"), role: .cancel) {}
        } message: {
            let count = model.history.entries.count
            Text(
                L10n.string(
                    count == 1 ? "history.deleteWarningSingular" : "history.deleteWarning",
                    ["count": String(count)]))
        }
    }

    private var history: some View {
        VStack {
            HistorySearchField(model: model)
            HStack {
                Picker(L10n.string("history.filter"), selection: $model.historyFilters.status) {
                    Text(L10n.string("common.all")).tag(HistoryStatusFilter.all)
                    Text(L10n.string("response.complete")).tag(HistoryStatusFilter.success)
                    Text(L10n.string("response.error")).tag(HistoryStatusFilter.error)
                }
                .labelsHidden()
                .frame(maxWidth: 120)
                Button {
                    model.historyFiltersOpen = true
                } label: {
                    Image(systemName: "line.3.horizontal.decrease")
                }
                .accessibilityLabel(L10n.string("history.filter"))
                .help(L10n.string("history.filter"))
            }
            .padding(.horizontal, 8)
            if !model.historyFilters.isDefault {
                Text(
                    "\(L10n.string("history.filtersActive")) \(L10n.string("history.filterCount", ["filtered": String(filteredHistory.count), "total": String(model.history.entries.count)]))"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 8)
            }
            List {
                if model.history.entries.isEmpty {
                    listEmptyState(title: "history.empty", description: "history.description")
                } else if filteredHistory.isEmpty {
                    Text(L10n.string("history.noMatches")).foregroundStyle(.secondary)
                }
                ForEach(filteredHistory) { entry in
                    HStack(alignment: .top) {
                        if model.historyCompareMode {
                            Toggle(
                                "",
                                isOn: Binding(
                                    get: { model.historyCompareIds.contains(entry.id) },
                                    set: { _ in model.toggleHistoryCompare(entry.id) })
                            )
                            .labelsHidden()
                        }
                        Button {
                            if model.historyCompareMode {
                                model.toggleHistoryCompare(entry.id)
                            } else {
                                model.requestRestoreHistory(entry)
                            }
                        } label: {
                            VStack(alignment: .leading) {
                                Text("\(entry.providerName) / \(entry.modelId)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(historyListPreview(entry))
                                    .lineLimit(2)
                                    .foregroundStyle(entry.error == nil ? Color.primary : Color.red)
                                HStack(spacing: 4) {
                                    Text(formatRelativeTime(entry.createdAt))
                                        .help(L10n.formatDateTime(entry.createdAt))
                                    if let duration = entry.durationMs {
                                        Text("·")
                                        Text(L10n.string("history.duration", ["duration": String(Int(duration))]))
                                    }
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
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
            }
            if model.historyCompareMode, model.historyCompareIds.count == 2,
                let first = model.history.entries.first(where: { $0.id == model.historyCompareIds[0] }),
                let second = model.history.entries.first(where: { $0.id == model.historyCompareIds[1] })
            {
                historyCompare(first, second)
            }
            HStack {
                Button(
                    model.historyCompareMode
                        ? L10n.string("history.exitPromptCompare") : L10n.string("history.comparePromptDiffs")
                ) {
                    model.historyCompareMode.toggle()
                    if !model.historyCompareMode { model.historyCompareIds = [] }
                }
                Button(L10n.string("history.export")) {
                    if let file = try? historyExportFile(model.history.entries, providers: model.providers.providers) {
                        model.export(file)
                    }
                }
                Button(L10n.string("history.clear")) { confirmClearHistory = true }
                    .disabled(model.history.entries.isEmpty)
            }
            .padding(8)
        }
    }

    private func historyCompare(_ first: HistoryEntry, _ second: HistoryEntry) -> some View {
        let promptA = formatHistoryPrompt(first)
        let promptB = formatHistoryPrompt(second)
        let similarity = jaccardSimilarity(promptA, promptB)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(
                    "\(first.providerName) / \(first.modelId) \(L10n.string("history.vs")) \(second.providerName) / \(second.modelId)"
                )
                .font(.caption)
                .lineLimit(1)
                Spacer()
                Text(L10n.string("history.similarity", ["percent": String(format: "%.1f", similarity * 100)]))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(L10n.string("history.promptDiff")).font(.caption2).foregroundStyle(.secondary)
            ScrollView {
                DiffTextView(segments: diffWords(promptA, promptB))
            }
            .frame(maxHeight: 100)
        }
        .padding(8)
    }

    private var collections: some View {
        VStack {
            ClearableSearchField(title: L10n.string("collections.search"), text: $model.collectionSearch)
                .padding(.horizontal, 8)
            List {
                Button(L10n.string("collections.newFolder")) {
                    model.nameDraft = ""
                    model.namePrompt = .newFolder
                }
                if model.collections.savedRequests.isEmpty && model.collections.collections.isEmpty {
                    listEmptyState(title: "collections.noSavedRequests", description: "collections.emptyDescription")
                } else if !collectionQuery.isEmpty, visibleCollections.isEmpty, filteredSavedRequests(in: nil).isEmpty {
                    listEmptyState(title: "collections.noResults", description: "collections.noResultsDescription")
                }
                ForEach(visibleCollections) { collection in
                    Section {
                        if folderExpanded(collection.id, searching: !collectionQuery.isEmpty) {
                            savedRequestFolderContents(filteredSavedRequests(in: collection.id))
                        }
                    } header: {
                        folderHeader(
                            title: collection.name, count: filteredSavedRequests(in: collection.id).count,
                            id: collection.id, searching: !collectionQuery.isEmpty)
                    }
                    .contextMenu {
                        Button(L10n.string("collections.renameFolder")) {
                            model.nameDraft = collection.name
                            model.namePrompt = .renameFolder(collection.id)
                        }
                        Button(L10n.string("common.delete"), role: .destructive) {
                            askToDelete(.collection(id: collection.id, name: collection.name))
                        }
                    }
                }
                if ungroupedRequestsVisible {
                    Section {
                        if folderExpanded("ungrouped", searching: !collectionQuery.isEmpty) {
                            savedRequestFolderContents(filteredSavedRequests(in: nil))
                        }
                    } header: {
                        folderHeader(
                            title: L10n.string("collections.ungrouped"),
                            count: filteredSavedRequests(in: nil).count, id: "ungrouped",
                            searching: !collectionQuery.isEmpty)
                    }
                }
            }
        }
    }

    private var evals: some View {
        VStack {
            HStack {
                ClearableSearchField(
                    title: L10n.string("collections.search"), text: $model.evalSearch,
                    accessibilityLabel: L10n.string("eval.searchCollectionsAria"))
                Button {
                    model.requestNewRequest()
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .help(L10n.string("navigation.newRequest"))
                .accessibilityLabel(L10n.string("navigation.newRequest"))
                Button(L10n.string("collections.newFolder")) {
                    model.nameDraft = ""
                    model.namePrompt = .newEvalFolder
                }
                Button {
                    model.beginSaveEvalRun()
                } label: {
                    Image(systemName: "square.and.arrow.down")
                }
                .disabled(!model.canSaveCurrentEvalRun)
                .help(L10n.string("eval.saveCurrentRun"))
                .accessibilityLabel(L10n.string("eval.saveCurrentRun"))
            }
            .padding(.horizontal, 8)
            List {
                if model.evalRuns.records.isEmpty && model.evalRuns.collections.isEmpty {
                    listEmptyState(title: "eval.noSavedRuns", description: "eval.noSavedRunsDescription")
                } else if !evalQuery.isEmpty, visibleEvalCollections.isEmpty, filteredEvalRuns(in: nil).isEmpty {
                    listEmptyState(title: "collections.noResults", description: "eval.noResultsDescription")
                }
                ForEach(visibleEvalCollections) { collection in
                    Section {
                        if folderExpanded("eval-\(collection.id)", searching: !evalQuery.isEmpty) {
                            evalFolderContents(filteredEvalRuns(in: collection.id))
                        }
                    } header: {
                        folderHeader(
                            title: collection.name, count: filteredEvalRuns(in: collection.id).count,
                            id: "eval-\(collection.id)", searching: !evalQuery.isEmpty)
                    }
                    .contextMenu {
                        Button(L10n.string("eval.renameFolderTitle")) {
                            model.nameDraft = collection.name
                            model.namePrompt = .renameEvalFolder(collection.id)
                        }
                        Button(L10n.string("common.delete"), role: .destructive) {
                            askToDelete(.evalFolder(id: collection.id, name: collection.name))
                        }
                    }
                }
                if ungroupedEvalRunsVisible {
                    Section {
                        if folderExpanded("eval-ungrouped", searching: !evalQuery.isEmpty) {
                            evalFolderContents(filteredEvalRuns(in: nil))
                        }
                    } header: {
                        folderHeader(
                            title: L10n.string("collections.ungrouped"), count: filteredEvalRuns(in: nil).count,
                            id: "eval-ungrouped", searching: !evalQuery.isEmpty)
                    }
                }
            }
        }
    }

    private var filteredHistory: [HistoryEntry] {
        filterHistoryEntries(model.history.entries, filters: model.historyFilters)
    }

    private func folderExpanded(_ id: String, searching: Bool) -> Bool {
        searching || !collapsedFolders.contains(id)
    }

    private var collectionQuery: String {
        model.collectionSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var visibleCollections: [Collection] {
        let query = collectionQuery
        guard !query.isEmpty else { return model.collections.collections }
        return model.collections.collections.filter { collection in
            collection.name.lowercased().contains(query)
                || model.collections.savedRequests(in: collection.id).contains {
                    $0.name.lowercased().contains(query)
                }
        }
    }

    private var ungroupedRequestsVisible: Bool {
        let query = collectionQuery
        if query.isEmpty { return true }
        if L10n.string("collections.ungrouped").lowercased().contains(query) { return true }
        return !filteredSavedRequests(in: nil).isEmpty
    }

    private func filteredSavedRequests(in collectionId: String?) -> [SavedRequest] {
        let query = collectionQuery
        let requests = model.collections.savedRequests(in: collectionId)
        guard !query.isEmpty else { return requests }
        let folderName =
            collectionId.flatMap { id in model.collections.collections.first { $0.id == id }?.name }
            ?? L10n.string("collections.ungrouped")
        if folderName.lowercased().contains(query) { return requests }
        return requests.filter { $0.name.lowercased().contains(query) }
    }

    @ViewBuilder
    private func savedRequestFolderContents(_ requests: [SavedRequest]) -> some View {
        if requests.isEmpty {
            Text(L10n.string("collections.noSavedRequests"))
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            ForEach(requests) { saved in
                savedRequestRow(saved)
            }
        }
    }

    @ViewBuilder
    private func evalFolderContents(_ records: [EvalRunRecord]) -> some View {
        if records.isEmpty {
            Text(L10n.string("eval.noSavedRuns"))
                .font(.caption)
                .foregroundStyle(.secondary)
        } else {
            ForEach(records) { record in
                evalRunRow(record)
            }
        }
    }

    private func savedRequestRow(_ saved: SavedRequest) -> some View {
        Button {
            model.requestLoadSavedRequest(saved)
        } label: {
            VStack(alignment: .leading) {
                Text(saved.name)
                    .fontWeight(saved.id == model.composer.snapshot.activeSavedRequestId ? .semibold : .regular)
                Text("\(saved.providerName) / \(saved.modelId)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(savedRequestPreview(saved))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(L10n.string("collections.renameRequest")) {
                model.nameDraft = saved.name
                model.namePrompt = .renameRequest(saved.id)
            }
            Menu(L10n.string("eval.moveTo")) {
                Button(L10n.string("collections.ungrouped")) {
                    Task { await model.moveSavedRequest(saved.id, to: nil) }
                }
                ForEach(model.collections.collections) { collection in
                    Button(collection.name) {
                        Task { await model.moveSavedRequest(saved.id, to: collection.id) }
                    }
                }
            }
            Button(L10n.string("common.delete"), role: .destructive) {
                askToDelete(.savedRequest(id: saved.id, name: saved.name))
            }
        }
    }

    private var evalQuery: String {
        model.evalSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var visibleEvalCollections: [EvalCollection] {
        let query = evalQuery
        guard !query.isEmpty else { return model.evalRuns.collections }
        return model.evalRuns.collections.filter { collection in
            collection.name.lowercased().contains(query)
                || model.evalRuns.records.contains {
                    $0.collectionId == collection.id
                        && ($0.name ?? L10n.string("eval.untitledRun")).lowercased().contains(query)
                }
        }
    }

    private var ungroupedEvalRunsVisible: Bool {
        let query = evalQuery
        if query.isEmpty { return true }
        if L10n.string("collections.ungrouped").lowercased().contains(query) { return true }
        return !filteredEvalRuns(in: nil).isEmpty
    }

    private func filteredEvalRuns(in collectionId: String?) -> [EvalRunRecord] {
        let query = evalQuery
        let records = model.evalRuns.records.filter { $0.collectionId == collectionId }
        guard !query.isEmpty else { return records }
        let folderName =
            collectionId.flatMap { id in model.evalRuns.collections.first { $0.id == id }?.name }
            ?? L10n.string("collections.ungrouped")
        if folderName.lowercased().contains(query) { return records }
        return records.filter {
            ($0.name ?? L10n.string("eval.untitledRun")).lowercased().contains(query)
        }
    }

    private func evalRunRow(_ record: EvalRunRecord) -> some View {
        Button {
            model.loadEvalRun(record)
        } label: {
            VStack(alignment: .leading) {
                Text(record.name ?? L10n.string("eval.untitledRun"))
                Text(evalRunSummary(record)).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 4) {
                    Text(formatRelativeTime(record.createdAt))
                    if let winner = record.judgeResult?.winnerRunnerId,
                        let label = record.runners.first(where: { $0.id == winner })?.label
                    {
                        Text("·")
                        Text(L10n.string("eval.winnerLine", ["label": label]))
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(L10n.string("eval.rename")) {
                model.nameDraft = record.name ?? ""
                model.namePrompt = .renameEvalRun(record.id)
            }
            Menu(L10n.string("eval.moveTo")) {
                Button(L10n.string("collections.ungrouped")) {
                    Task { await model.moveEvalRun(record.id, to: nil) }
                }
                ForEach(model.evalRuns.collections) { collection in
                    Button(collection.name) {
                        Task { await model.moveEvalRun(record.id, to: collection.id) }
                    }
                }
            }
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
                askToDelete(.evalRun(id: record.id, name: record.name ?? L10n.string("eval.untitledRun")))
            }
        }
    }

    private func folderHeader(title: String, count: Int, id: String, searching: Bool) -> some View {
        Button {
            if collapsedFolders.contains(id) {
                collapsedFolders.remove(id)
            } else {
                collapsedFolders.insert(id)
            }
        } label: {
            HStack {
                Image(
                    systemName: !searching && collapsedFolders.contains(id) ? "chevron.right" : "chevron.down")
                Text(title)
                Spacer()
                Text("\(count)").foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    private func listEmptyState(title: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.string(title)).font(.callout.weight(.medium))
            Text(L10n.string(description)).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }

    private func askToDelete(_ item: PendingDelete) {
        pendingDelete = item
        confirmDelete = true
    }

    private var deleteTitle: String {
        switch pendingDelete {
        case .collection: L10n.string("collections.deleteFolderQuestion")
        case .savedRequest: L10n.string("collections.deleteRequestQuestion")
        case .evalFolder: L10n.string("eval.deleteFolderTitle")
        case .evalRun: L10n.string("eval.deleteRunTitle")
        case nil: ""
        }
    }

    private var deleteMessage: String {
        switch pendingDelete {
        case .collection(_, let name):
            L10n.string("collections.deleteFolderWarning", ["name": name])
        case .savedRequest(_, let name):
            L10n.string("collections.deleteRequestWarning", ["name": name])
        case .evalFolder(_, let name):
            L10n.string("eval.deleteFolderDescription", ["name": name])
        case .evalRun(_, let name):
            L10n.string("eval.deleteRunDescription", ["name": name])
        case nil: ""
        }
    }

    private func performDelete(_ pending: PendingDelete?) async {
        do {
            switch pending {
            case .collection(let id, _):
                let deleted = try await model.collections.deleteCollection(id)
                model.forgetDeletedSavedRequests(deleted, collectionId: id)
                model.toasts.show(L10n.string("collections.folderDeleted"))
            case .savedRequest(let id, _):
                try await model.collections.deleteSavedRequest(id)
                model.forgetDeletedSavedRequests([id])
                model.toasts.show(L10n.string("collections.requestDeleted"))
            case .evalFolder(let id, _):
                try await model.evalRuns.deleteCollection(id)
                model.toasts.show(L10n.string("eval.folderDeletedToast"))
            case .evalRun(let id, _):
                try await model.evalRuns.remove(id)
                model.toasts.show(L10n.string("eval.runDeletedToast"))
            case nil:
                break
            }
        } catch {
            model.toasts.show(error.localizedDescription)
        }
    }
}

struct HistorySearchField: View {
    @Bindable var model: AppModel
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            TextField(L10n.string("history.search"), text: $model.historyFilters.searchQuery)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
            if !model.historyFilters.searchQuery.isEmpty {
                Button {
                    model.historyFilters.searchQuery = ""
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .help(L10n.string("common.clearSearch"))
                .accessibilityLabel(L10n.string("common.clearSearch"))
            }
        }
        .padding(.horizontal, 8)
        .onChange(of: model.ui.historySearchFocusGen) { _, _ in focused = true }
    }
}

struct ClearableSearchField: View {
    var title: String
    @Binding var text: String
    var accessibilityLabel: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            TextField(title, text: $text)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(accessibilityLabel ?? title)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .help(L10n.string("common.clearSearch"))
                .accessibilityLabel(L10n.string("common.clearSearch"))
            }
        }
    }
}

struct HistoryFiltersSheet: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.string("history.filtersTitle")).font(.title2)
            Text(L10n.string("history.filtersDescription")).foregroundStyle(.secondary)
            Picker(L10n.string("history.provider"), selection: $model.historyFilters.providerId) {
                Text(L10n.string("history.allProviders")).tag("all")
                ForEach(buildHistoryProviderOptions(model.history.entries)) { option in
                    Text(option.name).tag(option.id)
                }
            }
            Picker(L10n.string("history.model"), selection: $model.historyFilters.modelId) {
                Text(L10n.string("history.allModels")).tag("all")
                ForEach(buildHistoryModelOptions(model.history.entries), id: \.self) { modelId in
                    Text(modelId).tag(modelId)
                }
            }
            HStack {
                Text(L10n.string("history.statusCode"))
                Spacer()
                Menu {
                    ForEach(HistoryStatusCodeClassFilter.allCases, id: \.self) { value in
                        Button(httpStatusMenuLabel(value)) { model.historyFilters.statusCodeClass = value }
                    }
                } label: {
                    Text(httpStatusFilterLabel(model.historyFilters.statusCodeClass))
                }
            }
            Picker(L10n.string("history.dateRange"), selection: $model.historyFilters.dateRange) {
                Text(L10n.string("history.dateAnyTime")).tag(HistoryDateRangeFilter.all)
                Text(L10n.string("history.dateToday")).tag(HistoryDateRangeFilter.today)
                Text(L10n.string("history.dateLast7Days")).tag(HistoryDateRangeFilter.last7Days)
                Text(L10n.string("history.dateLast30Days")).tag(HistoryDateRangeFilter.last30Days)
            }
            Picker(L10n.string("history.folder"), selection: $model.historyFilters.collectionId) {
                Text(L10n.string("history.allFolders")).tag("all")
                ForEach(model.collections.collections) { collection in
                    Text(collection.name).tag(collection.id)
                }
            }
            Picker(L10n.string("history.savedRequest"), selection: $model.historyFilters.savedRequestId) {
                Text(L10n.string("history.allRequests")).tag("all")
                ForEach(model.collections.savedRequests) { saved in
                    Text(saved.name).tag(saved.id)
                }
            }
            HStack {
                Button(L10n.string("history.clearAllFilters")) { model.historyFilters = .default }
                Spacer()
                Button(L10n.string("common.close")) { model.historyFiltersOpen = false }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

private func evalRunSummary(_ record: EvalRunRecord) -> String {
    let ok = record.results.filter { $0.status == .success }.count
    let key = record.runners.count == 1 ? "eval.runSummarySingular" : "eval.runSummary"
    return L10n.string(key, ["runners": String(record.runners.count), "ok": String(ok)])
}

private func httpStatusFilterLabel(_ value: HistoryStatusCodeClassFilter) -> String {
    switch value {
    case .all: L10n.string("history.anyHttp")
    case .none: L10n.string("history.noStatus")
    case .xx2, .xx3, .xx4, .xx5: value.rawValue
    }
}

private func httpStatusMenuLabel(_ value: HistoryStatusCodeClassFilter) -> String {
    value == .all ? L10n.string("history.anyHttpStatus") : httpStatusFilterLabel(value)
}
