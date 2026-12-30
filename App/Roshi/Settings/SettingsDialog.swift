import RoshiKit
import SwiftUI

struct SettingsDialog: View {
    var model: AppModel

    private static let width: CGFloat = 768
    private static let maxHeight: CGFloat = 720

    var body: some View {
        GeometryReader { window in
            ModalOverlay(onDismiss: model.requestCloseSettings) {
                card.frame(
                    width: min(Self.width, window.size.width - 32),
                    height: min(Self.maxHeight, window.size.height * 0.82))
            }
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L10n.string("settings.title"))
                    .textStyle(.heading.medium.solid.tracking(em: -0.025), Palette.foreground)
                Spacer()
                IconButton(
                    icon: .close, tint: Palette.foreground, tooltip: L10n.string("common.close"),
                    action: model.requestCloseSettings)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .hairlineBelow()
            HStack(spacing: 0) {
                SettingsNavigation(selection: model.ui.settingsPage) { model.ui.setSettingsOpen(true, page: $0) }
                Hairline(axis: .vertical)
                page.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(1)
        .background(Palette.background)
        .clipShape(RoundedRectangle(cornerRadius: Radius.extraLarge))
        .overlay { RoundedRectangle(cornerRadius: Radius.extraLarge).strokeBorder(Palette.border) }
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.string("settings.title"))
    }

    @ViewBuilder
    private var page: some View {
        switch model.ui.settingsPage {
        case .general: GeneralSettings(model: model)
        case .proxy: ProxySettings(model: model)
        case .providers: ProviderSettings(model: model)
        case .models: ModelSettings(model: model)
        case .environments: EnvironmentSettings(model: model)
        }
    }
}

private struct SettingsNavigation: View {
    var selection: SettingsPage
    var onSelect: (SettingsPage) -> Void

    private static let items: [(page: SettingsPage, title: String, icon: Icon)] = [
        (.general, "settings.general", .monitorCog),
        (.proxy, "settings.proxy", .network),
        (.providers, "settings.providers", .server),
        (.models, "settings.models", .boxes),
        (.environments, "settings.environments", .variable),
    ]

    var body: some View {
        VStack(spacing: 2) {
            ForEach(Self.items, id: \.page) { item in
                NavigationItem(
                    title: L10n.string(item.title), icon: item.icon, isSelected: item.page == selection
                ) { onSelect(item.page) }
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(width: 127)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.string("settings.sections"))
    }

    private struct NavigationItem: View {
        var title: String
        var icon: Icon
        var isSelected: Bool
        var action: () -> Void
        @State private var isHovered = false

        var body: some View {
            Button(action: action) {
                HStack(spacing: 8) {
                    IconView(icon)
                    Text(title).textStyle(.small.medium).fixedSize()
                }
                .foregroundStyle(isSelected || isHovered ? Palette.foreground : Palette.mutedForeground)
                .padding(.horizontal, 8)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .background(
                    Palette.muted.opacity(isSelected ? 0.5 : isHovered ? 0.3 : 0),
                    in: RoundedRectangle(cornerRadius: Radius.medium)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}

extension AppModel {
    /// Closes Settings, asking first when an environment has unsaved edits.
    func requestCloseSettings() {
        guard environmentDraft?.isDirty == true else { return closeSettings() }
        confirmDiscardEnvironmentDraft { self.closeSettings() }
    }

    private func closeSettings() {
        environmentDraft = nil
        ui.setSettingsOpen(false)
    }
}
