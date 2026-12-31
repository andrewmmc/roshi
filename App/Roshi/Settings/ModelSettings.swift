import RoshiKit
import SwiftUI

/// Picks which catalog models each provider offers.
struct ModelSettings: View {
    @Bindable var model: AppModel

    private var isRefreshing: Bool { model.catalog.status == .loading }

    var body: some View {
        SettingsPageLayout(
            title: L10n.string("settings.models"), description: L10n.string("models.description")
        ) {
            EmptyView()
        } content: {
            VStack(spacing: 0) {
                filters
                ScrollArea {
                    VStack(alignment: .leading, spacing: 24) {
                        if visibleProviders.isEmpty {
                            DashedNote(verticalPadding: 24) { Text(L10n.string("models.noProvidersConfigured")) }
                        }
                        ForEach(visibleProviders) { provider in
                            if provider.isBuiltIn {
                                BuiltInModelSection(model: model, provider: provider)
                            } else {
                                CustomModelSection(model: model, provider: provider)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }
            }
        } footer: {
            Button {
                Task { await model.refreshCatalog() }
            } label: {
                ActionLabel(
                    L10n.string(isRefreshing ? "models.refreshing" : "models.refreshCatalog"), icon: .refresh,
                    spacing: 8)
            }
            .buttonStyle(.quiet())
            .disabled(isRefreshing)
            Spacer(minLength: 0)
            SettingsCloseButton(model: model)
        }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextInput(
                placeholder: L10n.string("models.search"), text: $model.modelMarketSearch,
                leadingInset: 28, trailingInset: 28, accessibilityLabel: L10n.string("models.searchLabel")
            )
            .searchAdornments(text: $model.modelMarketSearch, leading: 8, iconSize: 14)
            HStack(spacing: 12) {
                FlowLayout(spacing: 6) {
                    providerChip(nil, L10n.string("common.all"))
                    ForEach(sortProvidersByName(model.providers.providers)) { providerChip($0.id, $0.name) }
                }
                Hairline(axis: .vertical, color: Palette.border.opacity(0.6)).frame(height: 16)
                FilterChip(title: L10n.string("models.addedOnly"), isOn: model.modelMarketAddedOnly) {
                    model.modelMarketAddedOnly.toggle()
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .hairlineBelow()
    }

    private func providerChip(_ id: String?, _ title: String) -> some View {
        FilterChip(title: title, isOn: model.ui.settingsModelsProviderId == id) {
            model.ui.settingsModelsProviderId = id
        }
    }

    /// A filter left over from a removed provider shows every provider.
    private var visibleProviders: [ProviderConfig] {
        let providers = sortProvidersByName(model.providers.providers)
        let filtered = providers.filter { $0.id == model.ui.settingsModelsProviderId }
        return filtered.isEmpty ? providers : filtered
    }
}

private struct FilterChip: View {
    var title: String
    var isOn: Bool
    var action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            LineText(title, .small.medium)
                .foregroundStyle(isOn || isHovered ? Palette.foreground : Palette.mutedForeground)
                .padding(.horizontal, 11)
                .frame(height: 22)
                .background(Palette.foreground.opacity(isOn ? 0.05 : 0), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(isOn ? Palette.foreground.opacity(0.2) : Palette.border)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct BuiltInModelSection: View {
    var model: AppModel
    var provider: ProviderConfig
    @State private var pendingId: String?

    var body: some View {
        let catalog = model.catalog.models(forProvider: provider.name)
        let rows = marketModels(
            provider: provider, catalog: catalog, addedOnly: model.modelMarketAddedOnly,
            query: model.modelMarketSearch)
        let isLoading = !model.modelMarketAddedOnly && model.catalog.status == .loading && catalog.isEmpty
        let hasFailed = !model.modelMarketAddedOnly && model.catalog.status == .error
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                ModelSectionTitle(provider.name)
                Spacer()
                Text(
                    L10n.string(
                        "models.addedCount",
                        ["picked": String(provider.models.count), "total": String(catalog.count)])
                )
                .font(TextStyle.caption.font)
                .foregroundStyle(Palette.mutedForeground)
            }
            if isLoading {
                DashedNote(alignment: .leading) {
                    HStack(spacing: 8) {
                        Spinner(size: 14)
                        Text(L10n.string("models.loadingCatalog"))
                    }
                }
            } else if hasFailed {
                failure
            } else if rows.isEmpty {
                DashedNote { Text(emptyMessage(catalogIsEmpty: catalog.isEmpty)) }
            }
            LazyVStack(spacing: 8) {
                ForEach(rows) { item in
                    ModelRow(item: item, capabilities: marketModelCapabilities(provider: provider, model: item)) {
                        toggleButton(item)
                    }
                }
            }
        }
    }

    private var failure: some View {
        DashedNote(alignment: .leading) {
            HStack(spacing: 8) {
                IconView(.alertCircle).foregroundStyle(Palette.destructive)
                Text(L10n.string("models.loadFailed", ["error": model.catalog.error.map { ": \($0)" } ?? "."]))
                Spacer()
                Button(L10n.string("common.retry")) { Task { await model.refreshCatalog() } }
                    .buttonStyle(.quiet(Palette.foreground))
            }
        }
    }

    private func emptyMessage(catalogIsEmpty: Bool) -> String {
        if model.modelMarketAddedOnly {
            return L10n.string(provider.models.isEmpty ? "models.noModelsAdded" : "models.noAddedModelsMatch")
        }
        return L10n.string(catalogIsEmpty ? "models.noCatalogModels" : "models.noModelsMatch")
    }

    private func toggleButton(_ item: ProviderModel) -> some View {
        let isAdded = provider.models.contains { $0.id == item.id }
        return Button {
            Task { await toggle(item, isAdded: isAdded) }
        } label: {
            ActionLabel(
                L10n.string(isAdded ? "models.added" : "common.add"), icon: isAdded ? .check : .plus, spacing: 4)
        }
        .buttonStyle(
            ActionButtonStyle(variant: isAdded ? .ghost : .outline, size: .small, textStyle: .small.medium)
        )
        .disabled(pendingId == item.id)
        .accessibilityLabel(
            L10n.string(isAdded ? "models.removeModelNamed" : "models.addModelNamed", ["name": item.menuTitle]))
    }

    private func toggle(_ item: ProviderModel, isAdded: Bool) async {
        pendingId = item.id
        defer { pendingId = nil }
        do {
            if isAdded {
                try await model.providers.removeModel(providerId: provider.id, modelId: item.id)
            } else {
                try await model.providers.addModel(providerId: provider.id, model: item)
            }
        } catch {
            model.toasts.show(error.localizedDescription)
        }
    }
}

private struct CustomModelSection: View {
    var model: AppModel
    var provider: ProviderConfig

    var body: some View {
        let rows = marketModels(provider: provider, catalog: [], addedOnly: true, query: model.modelMarketSearch)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    ModelSectionTitle(provider.name)
                    Text(L10n.string("providers.custom"))
                        .font(TextStyle.caption.font)
                        .foregroundStyle(Palette.mutedForeground)
                }
                Spacer()
                Button {
                    model.ui.openProviderSettings(providerId: provider.id)
                } label: {
                    ActionLabel(L10n.string("providers.edit"), icon: .settings, spacing: 4)
                }
                .buttonStyle(.quiet())
            }
            if rows.isEmpty {
                DashedNote {
                    Text(
                        L10n.string(provider.models.isEmpty ? "models.noModelsDefined" : "models.noModelsMatch"))
                }
            }
            ForEach(rows) { item in
                ModelRow(item: item) {
                    IconButton(
                        icon: .trash, hoverTint: Palette.destructive, tooltip: L10n.string("providers.removeModel"),
                        accessibilityLabel: L10n.string("models.removeModelNamed", ["name": item.menuTitle])
                    ) { Task { try? await model.providers.removeModel(providerId: provider.id, modelId: item.id) } }
                }
            }
        }
    }
}

private struct ModelSectionTitle: View {
    var title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .textStyle(.regular.medium.tracking(em: -0.025), Palette.foreground)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct ModelRow<Accessory: View>: View {
    var item: ProviderModel
    /// Shown as badges for catalog models.
    var capabilities: ModelCapabilities?
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text(item.menuTitle).textStyle(.regular.medium.tracking(em: -0.025), Palette.foreground)
                Text(item.id).textStyle(.caption.mono, Palette.mutedForeground).padding(.top, 2)
                if let capabilities { badges(capabilities).padding(.top, 6) }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            accessory
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .surface(
            Palette.background.opacity(0.8), border: Palette.border.opacity(0.6), radius: Radius.extraLarge)
    }

    private func badges(_ capabilities: ModelCapabilities) -> some View {
        HStack(spacing: 4) {
            if let context = formatContextTokens(capabilities.tokenLimits?.context) {
                Badge(
                    title: L10n.string("models.contextTokens", ["value": context]), variant: .outline,
                    textStyle: .caption.medium)
            }
            ForEach(capabilities.inputModalities.compactMap(marketModalityLabelKey), id: \.self) { key in
                let title = L10n.string(key)
                Badge(
                    title: title.prefix(1).uppercased() + title.dropFirst(), variant: .ghost, textStyle: .caption.medium
                )
            }
        }
    }
}

/// A dashed box for loading, error, and empty messages.
private struct DashedNote<Content: View>: View {
    var alignment = Alignment.center
    var verticalPadding: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .textStyle(.small, Palette.mutedForeground)
            .frame(maxWidth: .infinity, alignment: alignment)
            .padding(.horizontal, 13)
            .padding(.vertical, verticalPadding + 1)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.extraLarge)
                    .strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            }
    }
}
