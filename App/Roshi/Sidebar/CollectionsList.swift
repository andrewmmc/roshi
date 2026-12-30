import RoshiKit
import SwiftUI

struct CollectionsList: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            SidebarListHeader(model: model) {
                SidebarFolderActions(
                    saveTooltip: L10n.string("collections.saveCurrentRequest"), canSave: model.canSaveCurrentRequest,
                    onNewFolder: { model.askForName(.newFolder) }, onSave: model.beginSaveRequest)
            }
            SidebarFolderList(
                labels: .init(
                    emptyIcon: .folderOpen, emptyTitle: L10n.string("collections.noSavedRequests"),
                    emptyDescription: L10n.string("collections.emptyDescription"),
                    noResultsDescription: L10n.string("collections.noResultsDescription"),
                    emptyFolder: L10n.string("collections.noSavedRequests"),
                    folderMenu: L10n.string("collections.folderActions"),
                    search: L10n.string("collections.searchLabel")),
                search: $model.collectionSearch, folders: model.collections.collections, folderName: \.name,
                items: { model.collections.savedRequests(in: $0) }, itemName: \.name, folderMenu: folderMenu
            ) { SavedRequestRow(model: model, saved: $0) }
        }
    }

    private func folderMenu(_ folder: Collection) -> [MenuEntry] {
        sidebarFolderMenu {
            model.askForName(.renameFolder(folder.id), current: folder.name)
        } onDelete: {
            model.confirmDelete(
                title: "collections.deleteFolderQuestion", message: "collections.deleteFolderWarning",
                name: folder.name, doneToast: "collections.folderDeleted"
            ) {
                let deleted = try await model.collections.deleteCollection(folder.id)
                model.forgetDeletedSavedRequests(deleted, collectionId: folder.id)
            }
        }
    }
}

private struct SavedRequestRow: View {
    var model: AppModel
    var saved: SavedRequest

    var body: some View {
        let isActive = saved.id == model.composer.snapshot.activeSavedRequestId
        SidebarRow(isActive: isActive, menuLabel: L10n.string("collections.savedRequestActions")) {
            model.requestLoadSavedRequest(saved)
        } menu: {
            menu
        } content: {
            VStack(alignment: .leading, spacing: 2) {
                Text(saved.name).textStyle(.body.snug, Palette.foreground.opacity(0.85))
                Text(verbatim: "\(saved.providerName) / \(saved.modelId)")
                    .textStyle(.caption, Palette.mutedForeground)
                Text(savedRequestPreview(saved).singleLine).textStyle(.small, Palette.mutedForeground.opacity(0.7))
            }
            .lineLimit(1)
            .padding(.trailing, 32)
        }
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var menu: [MenuEntry] {
        sidebarItemMenu(
            folders: model.collections.collections.map { ($0.id, $0.name) }, currentFolder: saved.collectionId
        ) {
            model.askForName(.renameRequest(saved.id), current: saved.name)
        } onMove: { folder in
            Task { await model.moveSavedRequest(saved.id, to: folder) }
        } onDelete: {
            model.confirmDelete(
                title: "collections.deleteRequestQuestion", message: "collections.deleteRequestWarning",
                name: saved.name, doneToast: "collections.requestDeleted"
            ) {
                try await model.collections.deleteSavedRequest(saved.id)
                model.forgetDeletedSavedRequests([saved.id])
            }
        }
    }
}
