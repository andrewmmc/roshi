import RoshiKit
import SwiftUI

/// Shows what each `{{variable}}` in the open request resolves to.
struct EnvironmentPreviewSheet: View {
    var model: AppModel

    var body: some View {
        let preview = model.environmentPreview
        SideSheet(
            width: 448, title: L10n.string("environments.previewTitle"),
            description: L10n.string(
                "environments.previewDescription",
                ["name": preview.environmentName ?? L10n.string("environments.noEnvironmentSelected")]),
            onClose: { model.environmentPreviewOpen = false }
        ) {
            VStack(alignment: .leading, spacing: 0) {
                if !preview.hasPlaceholders {
                    note("environments.noPlaceholders")
                } else if preview.variables.isEmpty {
                    note("environments.noVariablesDefined")
                } else {
                    VStack(spacing: 8) {
                        ForEach(preview.variables) { EnvironmentPreviewRow(variable: $0) }
                    }
                }
                if !preview.missingVariables.isEmpty {
                    Text(
                        L10n.string(
                            "environments.missingVariables",
                            ["list": preview.missingVariables.joined(separator: ", ")])
                    )
                    .textStyle(.small, Palette.warningText)
                    .padding(.top, 16)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        } footer: {
        }
    }

    private func note(_ key: String) -> some View {
        Text(L10n.string(key)).textStyle(.small, Palette.mutedForeground).padding(8)
    }
}

private struct EnvironmentPreviewRow: View {
    var variable: EnvironmentVariablePreview

    var body: some View {
        let isMissing = variable.status == .missing
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(variable.key).textStyle(.small.medium.mono, Palette.foreground).lineLimit(1)
                Spacer(minLength: 0)
                Text(statusLabel)
                    .textCase(.uppercase)
                    .textStyle(.label, statusTint.text)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(statusTint.fill, in: Capsule())
            }
            Text(value).textStyle(.caption.mono, Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .surface(
            isMissing ? Palette.warningTint.opacity(0.05) : .clear,
            border: isMissing ? Palette.warningTint.opacity(0.4) : Palette.border
        )
        .opacity(variable.status == .unused ? 0.7 : 1)
        .accessibilityElement(children: .combine)
    }

    private var value: String {
        guard let value = variable.resolvedValue, !value.isEmpty else { return "—" }
        return variable.masked ? maskSecretValue(value) : value
    }

    private var statusLabel: String {
        switch variable.status {
        case .resolved: L10n.string("environments.statusResolved")
        case .missing: L10n.string("environments.statusMissing")
        case .unused: L10n.string("environments.statusUnused")
        }
    }

    private var statusTint: (text: Color, fill: Color) {
        switch variable.status {
        case .resolved: (Palette.insertedText, Palette.successTint.opacity(0.1))
        case .missing: (Palette.warningText, Palette.warningTint.opacity(0.1))
        case .unused: (Palette.mutedForeground, Palette.muted)
        }
    }
}
