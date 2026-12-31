import RoshiKit

/// Edits to one environment that are not saved yet.
struct EnvironmentDraft {
    let original: RoshiKit.Environment
    var name: String
    var variables: [EnvironmentVariable]

    init(_ environment: RoshiKit.Environment) {
        original = environment
        name = environment.name
        variables =
            environment.variables.isEmpty ? [EnvironmentVariable(key: "", value: "")] : environment.variables
    }

    var isDirty: Bool { environmentDraftIsDirty(original: original, name: name, variables: variables) }

    /// The editor always keeps at least one row.
    mutating func removeVariable(_ id: String) {
        variables.removeAll { $0.id == id }
        if variables.isEmpty { variables = [EnvironmentVariable(key: "", value: "")] }
    }
}

extension AppModel {
    /// Asks before dropping environment edits, then clears them and runs `action`.
    func confirmDiscardEnvironmentDraft(then action: @escaping () -> Void) {
        windowConfirm = WindowConfirm(
            title: L10n.string("environments.discardChanges"), message: L10n.string("environments.unsavedChanges"),
            confirmTitle: L10n.string("common.discard")
        ) {
            self.environmentDraft = nil
            action()
        }
    }
}
