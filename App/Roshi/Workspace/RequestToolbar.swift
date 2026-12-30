import RoshiKit
import SwiftUI

/// The Request view header. It wraps to two rows when the column is too narrow for one.
struct RequestToolbar: View {
    @Bindable var model: AppModel
    @State private var width: CGFloat = 0
    @State private var actionsWidth: CGFloat = 0

    /// View toggle, preview button, their gaps, and the header padding.
    private static let fixedWidth: CGFloat = 196

    private var isCompact: Bool {
        guard width > 0 else { return false }
        return width < Metrics.toolbarCompactWidth
            || width < Self.fixedWidth + SelectRow.minWidth + actionsWidth
    }

    var body: some View {
        Group {
            if isCompact { compact } else { regular }
        }
        .readingFrame { width = $0.width }
    }

    private var regular: some View {
        PanelHeader(spacing: 12) {
            HStack(spacing: 8) {
                OpenSidebarButton(model: model)
                ViewToggle(selection: $model.ui.mainView)
                SelectRow {
                    ProviderSelect(model: model)
                    ModelSelect(model: model)
                    EnvironmentSelect(model: model)
                }
                EnvironmentPreviewButton(model: model)
            }
            Spacer(minLength: 0)
            RequestActions(model: model, showsMenu: false)
                .fixedSize()
                .readingFrame { actionsWidth = $0.width }
        }
    }

    private var compact: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                OpenSidebarButton(model: model)
                ViewToggle(selection: $model.ui.mainView)
                Spacer(minLength: 0)
                RequestActions(model: model, showsMenu: true).fixedSize()
            }
            SelectRow {
                ProviderSelect(model: model)
                ModelSelect(model: model)
                EnvironmentSelect(model: model)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .hairlineBelow(Palette.border.opacity(0.7))
    }
}

/// Draft status, token estimate, and the Send or Stop button.
private struct RequestActions: View {
    var model: AppModel
    var showsMenu: Bool

    var body: some View {
        HStack(spacing: 8) {
            DraftStatus(model: model)
            TokenCountBadge(model: model)
            if showsMenu {
                IconMenu(label: L10n.string("request.moreActions")) {
                    MenuItem(L10n.string("request.envPreview"), icon: .eye) { model.environmentPreviewOpen = true }
                }
            }
            if model.response.isLoading { stopButton } else { SendButton(model: model) }
        }
    }

    private var stopButton: some View {
        Button(action: model.cancelSend) {
            ActionLabel(L10n.string("request.stop"), icon: .square, shortcut: "Esc")
        }
        .buttonStyle(ActionButtonStyle(variant: .destructive, size: .small))
    }
}

/// Send joined to a menu that copies the prompt to the Eval view.
private struct SendButton: View {
    var model: AppModel

    var body: some View {
        let disabledReason = model.sendDisabledReason
        HStack(spacing: 0) {
            Button(action: model.send) {
                ActionLabel(L10n.string("request.send"), icon: .send, shortcut: "⌘↵")
            }
            .buttonStyle(ActionButtonStyle(size: .small, corners: .leading))
            .disabled(disabledReason != nil)
            .tooltip(disabledReason ?? "", edge: .bottom, delay: .zero)
            .accessibilityHint(disabledReason ?? "")
            MenuTrigger {
                PopupMenu(
                    kind: .dropdown(.trailing),
                    entries: [
                        .item(
                            MenuItem(L10n.string("request.compareAcrossModels"), icon: .gitCompare) {
                                model.comparePromptAcrossModels()
                            })
                    ], minWidth: 256, usesSmallText: true)
            } label: { _ in
                IconView(.chevronDown)
                    .foregroundStyle(Palette.primaryForeground)
                    .padding(.leading, 1)
                    .frame(width: 28, height: 28)
                    .background(Palette.primary, in: Self.chevronShape)
                    .overlay(alignment: .leading) {
                        Hairline(axis: .vertical, color: Palette.primaryForeground.opacity(0.2))
                    }
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.string("request.moreSendActions"))
        }
    }

    private static let chevronShape = UnevenRoundedRectangle(
        bottomTrailingRadius: Radius.large, topTrailingRadius: Radius.large)
}

private struct DraftStatus: View {
    var model: AppModel

    var body: some View {
        if model.hasComposerDraft {
            let failed = model.draftStatus == .failed
            HStack(spacing: 6) {
                Circle().fill(dotColor).frame(width: 6, height: 6)
                Text(L10n.string(labelKey)).textStyle(.small, failed ? Palette.destructive : Palette.mutedForeground)
            }
            .help(L10n.string(failed ? "request.draftErrorTitle" : "request.draftSavedTitle"))
            .accessibilityElement(children: .combine)
        }
    }

    private var labelKey: String {
        switch model.draftStatus {
        case .saving: "request.draftSaving"
        case .failed: "request.draftError"
        case .saved, .idle: "request.draftSaved"
        }
    }

    private var dotColor: Color {
        switch model.draftStatus {
        case .saving: Palette.warningTint
        case .failed: Palette.destructive
        case .saved, .idle: Palette.success
        }
    }
}

private struct TokenCountBadge: View {
    var model: AppModel
    @State private var isHovered = false

    var body: some View {
        let count = estimateTokenCount(
            messages: model.composer.messages, systemPrompt: model.composer.snapshot.systemPrompt)
        if count > 0 {
            Text(L10n.string("request.tokenEstimate", ["count": formatCount(count)]))
                .textStyle(.small.mono, isHovered ? Palette.foreground : Palette.mutedForeground)
                .onHover { isHovered = $0 }
                .tooltip(
                    L10n.string("request.tokenEstimateDetail", ["count": L10n.formatNumber(Double(count))]),
                    edge: .bottom, delay: .zero)
        }
    }
}
