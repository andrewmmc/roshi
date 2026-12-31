import RoshiKit
import SwiftUI

/// Folders, search, and empty states shared by the collections and eval run lists.
struct SidebarFolderList<Folder: Identifiable, Item: Identifiable, Row: View>: View
where Folder.ID == String {
    /// Text that differs between the two lists.
    struct Labels {
        var emptyIcon: Icon
        var emptyTitle: String
        var emptyDescription: String
        var noResultsDescription: String
        var emptyFolder: String
        var folderMenu: String
        var search: String
    }

    var labels: Labels
    @Binding var search: String
    var folders: [Folder]
    var folderName: (Folder) -> String
    /// Items of a folder, or the ungrouped ones for nil.
    var items: (String?) -> [Item]
    var itemName: (Item) -> String
    @MenuBuilder var folderMenu: (Folder) -> [MenuEntry]
    @ViewBuilder var row: (Item) -> Row
    @State private var collapsed: Set<String> = []

    private static var ungroupedId: String { "ungrouped" }

    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    var body: some View {
        let isEmpty = folders.isEmpty && items(nil).isEmpty
        let visible = folders.filter { matches(folderName($0)) || !filteredItems(in: $0).isEmpty }
        let ungrouped = filtered(items(nil), folderName: L10n.string("collections.ungrouped"))
        if !isEmpty {
            SidebarSearchBar(
                placeholder: L10n.string("collections.search"), text: $search, accessibilityLabel: labels.search)
        }
        ScrollArea {
            if isEmpty {
                EmptyState(
                    icon: labels.emptyIcon, title: labels.emptyTitle, description: labels.emptyDescription,
                    isCompact: true)
            } else if visible.isEmpty, ungrouped.isEmpty, !query.isEmpty {
                EmptyState(
                    icon: .search, title: L10n.string("collections.noResults"),
                    description: labels.noResultsDescription, isCompact: true)
            } else {
                VStack(spacing: 8) {
                    ForEach(visible) { folder in
                        let folderItems = filteredItems(in: folder)
                        SidebarFolder(
                            name: folderName(folder), count: folderItems.count, isExpanded: expansion(folder.id),
                            emptyText: labels.emptyFolder, menuLabel: labels.folderMenu,
                            menu: { folderMenu(folder) }
                        ) { ForEach(folderItems, content: row) }
                    }
                    if !ungrouped.isEmpty {
                        SidebarFolder(
                            name: L10n.string("collections.ungrouped"), count: ungrouped.count,
                            isExpanded: expansion(Self.ungroupedId), menu: { [] }
                        ) { ForEach(ungrouped, content: row) }
                    }
                }
                .padding(8)
            }
        }
    }

    private func matches(_ name: String) -> Bool { query.isEmpty || name.lowercased().contains(query) }

    private func filteredItems(in folder: Folder) -> [Item] {
        filtered(items(folder.id), folderName: folderName(folder))
    }

    /// A folder whose name matches keeps all its items.
    private func filtered(_ items: [Item], folderName: String) -> [Item] {
        matches(folderName) ? items : items.filter { matches(itemName($0)) }
    }

    private func expansion(_ id: String) -> Binding<Bool> {
        Binding(
            get: { !query.isEmpty || !collapsed.contains(id) },
            set: { isExpanded in
                if isExpanded { collapsed.remove(id) } else { collapsed.insert(id) }
            })
    }
}

/// The New folder and Save buttons in a list header.
struct SidebarFolderActions: View {
    var saveTooltip: String
    var canSave: Bool
    var onNewFolder: () -> Void
    var onSave: () -> Void

    var body: some View {
        IconButton(icon: .folderPlus, tooltip: L10n.string("collections.newFolder"), action: onNewFolder)
        IconButton(icon: .save, tooltip: saveTooltip, action: onSave).disabled(!canSave)
    }
}

/// Rename, Move to, and Delete for a saved request or eval run.
@MainActor @MenuBuilder
func sidebarItemMenu(
    folders: [(id: String, name: String)], currentFolder: String?, onRename: @escaping () -> Void,
    onMove: @escaping (String?) -> Void, onDelete: @escaping () -> Void
) -> [MenuEntry] {
    MenuItem(L10n.string("common.rename"), icon: .pencil, action: onRename)
    MenuItem(L10n.string("eval.moveTo"), icon: .folderOpen) {
        if currentFolder != nil {
            MenuItem(L10n.string("collections.ungrouped"), icon: .folder) { onMove(nil) }
        }
        for folder in folders where folder.id != currentFolder {
            MenuItem(folder.name, icon: .folder) { onMove(folder.id) }
        }
    }
    MenuSeparator()
    MenuItem(L10n.string("common.delete"), icon: .trash, isDestructive: true, action: onDelete)
}

@MainActor @MenuBuilder
func sidebarFolderMenu(onRename: @escaping () -> Void, onDelete: @escaping () -> Void) -> [MenuEntry] {
    MenuItem(L10n.string("common.rename"), icon: .pencil, action: onRename)
    MenuSeparator()
    MenuItem(L10n.string("common.delete"), icon: .trash, isDestructive: true, action: onDelete)
}

extension AppModel {
    func askForName(_ prompt: NamePrompt, current: String = "") {
        nameDraft = current
        namePrompt = prompt
    }

    /// Confirms, deletes, and reports the outcome.
    func confirmDelete(
        title: String, message: String, name: String, doneToast: String, perform: @escaping () async throws -> Void
    ) {
        windowConfirm = WindowConfirm(
            title: L10n.string(title), message: L10n.string(message, ["name": name]),
            confirmTitle: L10n.string("common.delete"),
            onConfirm: {
                Task {
                    do {
                        try await perform()
                        self.toasts.show(L10n.string(doneToast))
                    } catch {
                        self.toasts.show(error.localizedDescription)
                    }
                }
            })
    }
}
