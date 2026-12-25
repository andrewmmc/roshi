import RoshiKit
import SwiftUI

extension Notification.Name {
    static let roshiCloseSettings = Notification.Name("roshiCloseSettings")
}

/// Pending confirm shown over the main window, matching the original centered dialog.
struct WindowConfirm {
    var title: String
    var message: String
    var confirmTitle: String
    var onConfirm: () -> Void
    var onCancel: () -> Void = {}
}

/// Destructive action matching the original button: tinted fill and destructive label.
struct RoshiDestructiveButtonStyle: ButtonStyle {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(RoshiTheme.destructive(colorScheme))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoshiTheme.destructive(colorScheme).opacity(
                    configuration.isPressed
                        ? (colorScheme == .dark ? 0.30 : 0.20) : (colorScheme == .dark ? 0.20 : 0.10)
                ),
                in: RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
            )
            .opacity(isEnabled ? 1 : 0.5)
    }
}

/// Dimmed canvas overlay with a rounded dialog card, matching the original web dialogs.
struct RoshiDialogScrim<Content: View>: View {
    var onDismiss: () -> Void
    var width: CGFloat? = 384
    var alignment: Alignment = .center
    var topPadding: CGFloat = 0
    var dim: Bool = true
    @ViewBuilder var content: () -> Content
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack(alignment: alignment) {
            (dim ? Color.black.opacity(0.15) : Color.clear)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)
            content()
                .frame(width: width)
                .background(RoshiTheme.background(colorScheme))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(RoshiTheme.foreground(colorScheme).opacity(0.06), lineWidth: 1)
                }
                .shadow(color: Color.black.opacity(0.08), radius: 16, y: 8)
                .padding(.top, topPadding)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onExitCommand(perform: onDismiss)
    }
}

/// Left-edge sheet matching the original filter and environment preview panels.
struct RoshiSideSheet<Content: View>: View {
    var width: CGFloat
    var onDismiss: () -> Void
    @ViewBuilder var content: () -> Content
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
            content()
                .frame(width: width)
                .frame(maxHeight: .infinity, alignment: .top)
                .background(RoshiTheme.sidebar(colorScheme))
                .overlay(alignment: .trailing) {
                    RoshiHairline(axis: .vertical)
                }
            Color.black.opacity(0.15)
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onExitCommand(perform: onDismiss)
    }
}

struct RoshiConfirmDialog: View {
    var title: String
    var message: String
    var confirmTitle: String
    var onCancel: () -> Void
    var onConfirm: () -> Void
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(RoshiTheme.foreground(colorScheme))
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            RoshiHairline()
            HStack(spacing: 8) {
                Spacer()
                Button(L10n.string("common.cancel"), action: onCancel)
                    .buttonStyle(RoshiQuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(confirmTitle, action: onConfirm)
                    .buttonStyle(RoshiDestructiveButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
            .background(RoshiTheme.muted(colorScheme).opacity(0.3))
        }
    }
}

struct RoshiNamePromptDialog: View {
    @Bindable var model: AppModel
    @FocusState private var nameFocused: Bool
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let prompt = model.namePrompt
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text(prompt.map { L10n.string($0.titleKey) } ?? "")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(RoshiTheme.foreground(colorScheme))
                TextField(
                    prompt.map { L10n.string($0.placeholderKey) } ?? L10n.string("common.name"),
                    text: $model.nameDraft
                )
                .roshiInput()
                .focused($nameFocused)
                .accessibilityLabel(prompt.map { L10n.string($0.placeholderKey) } ?? L10n.string("common.name"))
            }
            .padding(16)
            RoshiHairline()
            HStack(spacing: 8) {
                Spacer()
                Button(L10n.string("common.cancel")) { model.namePrompt = nil }
                    .buttonStyle(RoshiQuietButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(prompt.map { L10n.string($0.submitKey) } ?? L10n.string("common.save")) {
                    guard let prompt else { return }
                    let name = model.nameDraft
                    Task { await model.applyNamePrompt(prompt, name: name) }
                }
                .buttonStyle(RoshiPrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)
            .background(RoshiTheme.muted(colorScheme).opacity(0.3))
        }
        .onAppear { nameFocused = true }
    }
}
