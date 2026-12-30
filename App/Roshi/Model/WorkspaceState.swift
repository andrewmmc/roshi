import Foundation

enum CodeGenerationState {
    case snippet(String)
    case unavailable(title: String, detail: String? = nil)
}

enum ResponseTab: String, CaseIterable, Identifiable {
    case chat, raw, headers, code
    var id: String { rawValue }
}

enum DraftPersistenceStatus: Equatable {
    case idle, saving, saved, failed
}

/// Work that waits for the user to accept losing unsaved changes.
enum DiscardAction: Equatable {
    case newRequest
    case closeTab(String)
    case restoreHistory(String)
    case loadSavedRequest(String)
}

enum NamePrompt: Identifiable, Equatable {
    case newFolder
    case renameFolder(String)
    case renameRequest(String)
    case newEvalFolder
    case renameEvalFolder(String)
    case renameEvalRun(String)

    var id: String {
        switch self {
        case .newFolder: "new-folder"
        case .renameFolder(let id): "rename-folder-\(id)"
        case .renameRequest(let id): "rename-request-\(id)"
        case .newEvalFolder: "new-eval-folder"
        case .renameEvalFolder(let id): "rename-eval-folder-\(id)"
        case .renameEvalRun(let id): "rename-eval-run-\(id)"
        }
    }

    var titleKey: String {
        switch self {
        case .newFolder, .newEvalFolder: "collections.newFolder"
        case .renameFolder: "collections.renameFolder"
        case .renameEvalFolder: "eval.renameFolderTitle"
        case .renameRequest: "collections.renameRequest"
        case .renameEvalRun: "eval.renameRunTitle"
        }
    }

    var placeholderKey: String {
        switch self {
        case .newFolder, .renameFolder: "collections.folderName"
        case .renameRequest: "collections.requestName"
        case .newEvalFolder, .renameEvalFolder: "eval.folderName"
        case .renameEvalRun: "eval.runName"
        }
    }

    var submitKey: String {
        switch self {
        case .newFolder: "common.create"
        case .newEvalFolder: "eval.create"
        case .renameFolder, .renameRequest: "common.rename"
        case .renameEvalFolder, .renameEvalRun: "eval.rename"
        }
    }
}

/// A destructive confirmation shown over the window.
struct WindowConfirm {
    var title: String
    var message: String
    var confirmTitle: String
    var isAlert = false
    var onConfirm: () -> Void
    var onCancel: () -> Void = {}
}
