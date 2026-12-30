import RoshiKit
import SwiftUI

struct GeneralSettings: View {
    var model: AppModel

    var body: some View {
        SettingsPageLayout(
            title: L10n.string("settings.general"), description: L10n.string("settings.configurePreferences")
        ) {
            VStack(spacing: 12) {
                PreferenceCard(
                    title: L10n.string("settings.darkMode"),
                    description: L10n.string("settings.darkModeDescription")
                ) {
                    Switch(isOn: isDark, accessibilityLabel: L10n.string("settings.darkMode"))
                }
                PreferenceCard(
                    icon: .languages, title: L10n.string("settings.language"),
                    description: L10n.string("settings.languageDescription")
                ) {
                    SelectField(
                        selection: language, options: AppLanguage.allCases.map { ($0, $0.displayName) },
                        textStyle: .regular, accessibilityLabel: L10n.string("settings.language")
                    )
                    .frame(width: 176)
                }
                PreferenceCard(
                    title: L10n.string("settings.resetApplication"),
                    description: L10n.string("settings.resetApplicationDescription")
                ) { resetButton }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
    }

    private var isDark: Binding<Bool> {
        Binding(get: { model.theme.theme == .dark }, set: { model.theme.setTheme($0 ? .dark : .light) })
    }

    private var language: Binding<AppLanguage> {
        Binding(get: { model.language.language }, set: { model.language.setLanguage($0) })
    }

    private var resetButton: some View {
        // The halves share one border.
        HStack(spacing: -1) {
            Button(action: confirmFullReset) {
                ActionLabel(L10n.string("common.reset"), icon: .reset, spacing: 4)
            }
            .buttonStyle(
                ActionButtonStyle(
                    variant: .outline, size: .small, foreground: Palette.destructive, corners: .leading))
            MenuTrigger {
                PopupMenu(kind: .dropdown(.trailing), entries: resetEntries, minWidth: 208)
            } label: { _ in
                ResetMenuLabel()
            }
            .accessibilityLabel(L10n.string("settings.moreResetOptions"))
        }
    }

    @MenuBuilder
    private var resetEntries: [MenuEntry] {
        MenuItem(
            L10n.string("settings.resetEntireApplication"), icon: .reset, isDestructive: true,
            action: confirmFullReset)
        MenuItem(L10n.string("settings.resetProvidersOnly"), icon: .server, isDestructive: true) {
            confirmReset("settings.resetProvidersQuestion", "settings.resetProvidersWarning") {
                await model.resetProvidersOnly()
            }
        }
    }

    private func confirmFullReset() {
        confirmReset("settings.resetEntireApplicationQuestion", "settings.resetEntireApplicationWarning") {
            await model.resetEntireApplication()
        }
    }

    private func confirmReset(_ title: String, _ message: String, perform: @escaping () async -> Void) {
        model.windowConfirm = WindowConfirm(
            title: L10n.string(title), message: L10n.string(message), confirmTitle: L10n.string("common.reset"),
            isAlert: true
        ) { Task { await perform() } }
    }
}

private struct ResetMenuLabel: View {
    @State private var isHovered = false

    var body: some View {
        let shape = UnevenRoundedRectangle(
            bottomTrailingRadius: Radius.medium, topTrailingRadius: Radius.medium)
        IconView(.chevronDown)
            .foregroundStyle(Palette.destructive)
            .frame(width: 28, height: 28)
            .background(isHovered ? Palette.outlineFillHover : Palette.outlineFill, in: shape)
            .overlay { shape.strokeBorder(Palette.outlineBorder) }
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}

/// One preference with its control at the right.
private struct PreferenceCard<Control: View>: View {
    var icon: Icon?
    var title: String
    var description: String
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    if let icon { IconView(icon).foregroundStyle(Palette.mutedForeground) }
                    Text(title).textStyle(.regular.medium, Palette.foreground)
                }
                Text(description)
                    .textStyle(.small, Palette.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            control
        }
        .padding(13)
        .surface(Palette.muted.opacity(0.2), border: Palette.border.opacity(0.7))
    }
}
