import RoshiKit
import SwiftUI

struct ProviderSelect: View {
    var model: AppModel

    var body: some View {
        SelectField(
            title: model.providers.selectedProvider?.name ?? L10n.string("request.provider"), textStyle: .body,
            minMenuWidth: 208, isPlaceholder: model.providers.selectedProvider == nil,
            accessibilityLabel: L10n.string("request.selectProvider")
        ) {
            for provider in sortProvidersByName(model.providers.providers) {
                MenuItem(provider.name, isSelected: provider.id == model.providers.selectedProviderId) {
                    Task { try? await model.providers.selectProvider(provider.id) }
                }
            }
            if !model.providers.providers.isEmpty { MenuSeparator() }
            MenuItem(L10n.string("request.addProvider"), icon: .plus) {
                model.ui.setSettingsOpen(true, page: .providers)
            }
        }
        .help(L10n.string("request.selectProvider"))
    }
}

struct ModelSelect: View {
    var model: AppModel

    var body: some View {
        let provider = model.providers.selectedProvider
        let selected = model.providers.selectedModel
        SelectField(
            title: selected?.menuTitle ?? L10n.string("request.model"), textStyle: .body, minMenuWidth: 256,
            isPlaceholder: selected == nil, accessibilityLabel: L10n.string("request.selectModel")
        ) {
            if let models = provider?.models, !models.isEmpty {
                for item in models {
                    MenuItem(item.menuTitle, isSelected: item.id == model.providers.selectedModelId) {
                        Task { try? await model.providers.selectModel(item.id) }
                    }
                }
            } else {
                MenuEntry.note(L10n.string("request.noModelsAvailable"))
            }
            if let provider {
                MenuSeparator()
                MenuItem(L10n.string("request.browseModels"), icon: .plus) {
                    model.ui.openModelMarket(providerId: provider.id)
                }
            }
        }
        .help(selected?.menuTitle ?? "")
    }
}

struct EnvironmentSelect: View {
    var model: AppModel

    var body: some View {
        let selected = model.environments.selectedEnvironment
        SelectField(
            title: selected?.name ?? L10n.string("environments.environment"), textStyle: .body, minMenuWidth: 224,
            isPlaceholder: selected == nil, accessibilityLabel: L10n.string("environments.select")
        ) {
            if model.environments.environments.isEmpty {
                MenuEntry.note(L10n.string("environments.noneAvailable"))
            }
            for environment in model.environments.environments {
                MenuItem(environment.name, isSelected: environment.id == selected?.id) {
                    model.environments.selectEnvironment(environment.id)
                }
            }
            MenuSeparator()
            MenuItem(L10n.string("environments.manage"), icon: .settings) {
                model.ui.setSettingsOpen(true, page: .environments)
            }
        }
        .help(L10n.string("environments.select"))
    }
}

struct EnvironmentPreviewButton: View {
    var model: AppModel

    var body: some View {
        let isMissing = !model.environmentPreview.missingVariables.isEmpty
        IconButton(
            icon: .eye, tint: isMissing ? Palette.warning : Palette.mutedForeground,
            hoverTint: isMissing ? Palette.warningText : Palette.foreground,
            tooltip: L10n.string("environments.previewTooltip")
        ) { model.environmentPreviewOpen = true }
    }
}

struct OpenSidebarButton: View {
    var model: AppModel

    var body: some View {
        if model.ui.sidebarCollapsed {
            IconButton(icon: .panelLeftOpen, tooltip: L10n.string("navigation.openSidebar")) {
                model.ui.sidebarCollapsed = false
            }
        }
    }
}

extension ProviderModel {
    var menuTitle: String { displayName.isEmpty ? id : displayName }
}

extension AppModel {
    var environmentPreview: EnvironmentPreview {
        let composer = workspaceComposer
        return buildEnvironmentPreview(
            messages: composer.messages, systemPrompt: composer.snapshot.systemPrompt,
            customHeaders: composer.snapshot.customHeaders, environment: environments.selectedEnvironment)
    }
}

/// Shares toolbar space between the provider, model, and environment selects like the web flex row:
/// the provider keeps its width, the environment stays compact, and the model takes the rest.
struct SelectRow: Layout {
    private static let spacing: CGFloat = 8
    private static let providerWidth: CGFloat = 150
    private static let providerMinWidth: CGFloat = 90
    private static let modelMinWidth: CGFloat = 140
    private static let environmentWidth: ClosedRange<CGFloat> = 80...150
    /// The provider and model pair asks for this much before the environment select grows.
    private static let pairBasis: CGFloat = 420

    static let minWidth = providerMinWidth * 2 + environmentWidth.lowerBound + spacing * 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let model = max(subviews[1].sizeThatFits(.unspecified).width, Self.modelMinWidth)
        let environment = clamp(subviews[2].sizeThatFits(.unspecified).width, to: Self.environmentWidth)
        let natural = Self.providerWidth + model + environment + Self.spacing * 2
        return CGSize(width: min(proposal.width ?? natural, natural), height: 32)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let available = bounds.width - Self.spacing * 2
        let environment = clamp((available + Self.spacing - Self.pairBasis) / 2, to: Self.environmentWidth)
        let pair = available - environment
        let provider = clamp(pair - Self.modelMinWidth, to: Self.providerMinWidth...Self.providerWidth)
        var x = bounds.minX
        for (subview, width) in zip(subviews, [provider, pair - provider, environment]) {
            subview.place(
                at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .init(width: width, height: 32))
            x += width + Self.spacing
        }
    }

    private func clamp(_ value: CGFloat, to range: ClosedRange<CGFloat>) -> CGFloat {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
