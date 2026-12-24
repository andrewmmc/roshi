import RoshiKit
import SwiftUI

struct ContentView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
        } detail: {
            VStack(spacing: 0) {
                toolbar
                Divider()
                FirstRunChecklist(model: model)
                if model.ui.mainView == .eval {
                    EvalView(model: model)
                } else {
                    HSplitView {
                        ComposerView(model: model)
                            .frame(minWidth: 360)
                        ResponseView(model: model)
                            .frame(minWidth: 360)
                    }
                }
            }
        }
        .sheet(isPresented: $model.ui.settingsOpen) {
            SettingsView(model: model)
                .frame(minWidth: 820, minHeight: 560)
        }
        .sheet(isPresented: $model.ui.commandPaletteOpen) {
            CommandPaletteView(model: model)
        }
        .sheet(isPresented: $model.ui.shortcutsOpen) {
            ShortcutsDialog(model: model)
        }
        .sheet(isPresented: $model.ui.aboutOpen) {
            AboutDialog(model: model)
        }
        .sheet(isPresented: $model.historyFiltersOpen) {
            HistoryFiltersSheet(model: model)
        }
        .alert(L10n.string("collections.saveRequest"), isPresented: $model.showSaveDialog) {
            TextField(L10n.string("common.name"), text: $model.saveName)
            Button(L10n.string("common.cancel"), role: .cancel) {}
            Button(L10n.string("common.save")) { Task { await model.saveCurrentRequest() } }
        }
        .overlay(alignment: .bottom) {
            ToastBanner(store: model.toasts)
        }
        .overlay {
            if let error = model.loadError {
                ContentUnavailableView(error, systemImage: "exclamationmark.triangle")
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Picker("", selection: $model.ui.mainView) {
                Text(L10n.string("navigation.request")).tag(MainView.request)
                Text(L10n.string("navigation.eval")).tag(MainView.eval)
            }
            .pickerStyle(.segmented)
            .frame(width: 180)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(model.tabs.tabs) { tab in
                        Button(tab.label.isEmpty ? L10n.string("navigation.newTab") : tab.label) {
                            model.selectTab(tab.id)
                        }
                        .buttonStyle(.bordered)
                        .tint(tab.id == model.tabs.activeTabId ? .accentColor : .secondary)
                        .contextMenu {
                            Button(L10n.string("common.delete")) { model.closeTab(tab.id) }
                        }
                    }
                    Button {
                        model.addTab()
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }

            Spacer()

            Picker(L10n.string("request.provider"), selection: providerBinding) {
                ForEach(model.providers.providers) { provider in
                    Text(provider.name).tag(Optional(provider.id))
                }
            }
            .frame(maxWidth: 180)

            Picker(L10n.string("request.model"), selection: modelBinding) {
                ForEach(model.providers.selectedProvider?.models ?? []) { item in
                    Text(item.displayName.isEmpty ? item.id : item.displayName).tag(Optional(item.id))
                }
            }
            .frame(maxWidth: 220)

            Picker(L10n.string("environments.environment"), selection: environmentBinding) {
                Text("—").tag(Optional<String>.none)
                ForEach(model.environments.environments) { environment in
                    Text(environment.name).tag(Optional(environment.id))
                }
            }
            .frame(maxWidth: 160)

            Button(L10n.string("common.save")) { model.showSaveDialog = true }
            Button {
                model.ui.settingsOpen = true
            } label: {
                Image(systemName: "gearshape")
            }
        }
        .padding(8)
    }

    private var providerBinding: Binding<String?> {
        Binding(
            get: { model.providers.selectedProviderId },
            set: { id in Task { try? await model.providers.selectProvider(id) } })
    }

    private var modelBinding: Binding<String?> {
        Binding(
            get: { model.providers.selectedModelId },
            set: { id in Task { try? await model.providers.selectModel(id) } })
    }

    private var environmentBinding: Binding<String?> {
        Binding(
            get: { model.environments.selectedEnvironmentId },
            set: { model.environments.selectEnvironment($0) })
    }
}

struct ToastBanner: View {
    var store: ToastStore

    var body: some View {
        VStack {
            ForEach(store.toasts) { toast in
                Text(toast.message)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
            }
        }
        .padding()
    }
}
