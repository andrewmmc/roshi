import RoshiKit
import SwiftUI

struct EvalRunsList: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            SidebarListHeader(model: model) {
                SidebarFolderActions(
                    saveTooltip: L10n.string("eval.saveCurrentRun"), canSave: model.canSaveCurrentEvalRun,
                    onNewFolder: { model.askForName(.newEvalFolder) }, onSave: model.beginSaveEvalRun)
            }
            SidebarFolderList(
                labels: .init(
                    emptyIcon: .barChart, emptyTitle: L10n.string("eval.noSavedRuns"),
                    emptyDescription: L10n.string("eval.noSavedRunsDescription"),
                    noResultsDescription: L10n.string("eval.noResultsDescription"),
                    emptyFolder: L10n.string("eval.noSavedRuns"), folderMenu: L10n.string("eval.folderActions"),
                    search: L10n.string("eval.searchCollectionsAria")),
                search: $model.evalSearch, folders: model.evalRuns.collections, folderName: \.name,
                items: { folder in model.evalRuns.records.filter { $0.collectionId == folder } },
                itemName: \.displayName, folderMenu: folderMenu
            ) { EvalRunRow(model: model, record: $0) }
        }
    }

    private func folderMenu(_ folder: EvalCollection) -> [MenuEntry] {
        sidebarFolderMenu {
            model.askForName(.renameEvalFolder(folder.id), current: folder.name)
        } onDelete: {
            model.confirmDelete(
                title: "eval.deleteFolderTitle", message: "eval.deleteFolderDescription", name: folder.name,
                doneToast: "eval.folderDeletedToast"
            ) { try await model.evalRuns.deleteCollection(folder.id) }
        }
    }
}

private struct EvalRunRow: View {
    var model: AppModel
    var record: EvalRunRecord

    var body: some View {
        SidebarRow(menuLabel: L10n.string("eval.runActions")) {
            model.loadEvalRun(record)
        } menu: {
            menu
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                Text(record.displayName).textStyle(.body.medium.snug, Palette.foreground.opacity(0.85))
                HStack(spacing: 0) {
                    Text(summary)
                    Spacer(minLength: 0)
                    Text(formatRelativeTime(record.createdAt))
                }
                .textStyle(.caption, Palette.mutedForeground)
                if let winner = record.winnerLabel {
                    Text(L10n.string("eval.winnerLine", ["label": winner]))
                        .textStyle(.caption, Palette.mutedForeground)
                }
            }
            .lineLimit(1)
            .padding(.trailing, 32)
        }
    }

    private var summary: String {
        let succeeded = record.results.count { $0.status == .success }
        return L10n.string(
            record.runners.count == 1 ? "eval.runSummarySingular" : "eval.runSummary",
            ["runners": String(record.runners.count), "ok": String(succeeded)])
    }

    private var menu: [MenuEntry] {
        sidebarItemMenu(
            folders: model.evalRuns.collections.map { ($0.id, $0.name) }, currentFolder: record.collectionId
        ) {
            model.askForName(.renameEvalRun(record.id), current: record.name ?? "")
        } onMove: { folder in
            Task { await model.moveEvalRun(record.id, to: folder) }
        } onDelete: {
            model.confirmDelete(
                title: "eval.deleteRunTitle", message: "eval.deleteRunDescription", name: record.displayName,
                doneToast: "eval.runDeletedToast"
            ) { try await model.evalRuns.remove(record.id) }
        }
    }
}

extension EvalRunRecord {
    fileprivate var displayName: String { name ?? L10n.string("eval.untitledRun") }

    fileprivate var winnerLabel: String? {
        guard let winner = judgeResult?.winnerRunnerId else { return nil }
        return runners.first { $0.id == winner }?.label
    }
}
