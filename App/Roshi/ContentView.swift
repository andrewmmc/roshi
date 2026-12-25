import AppKit
import RoshiKit
import SwiftUI

struct ContentView: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.scenePhase) private var scenePhase
    @FocusState private var focusedTabID: String?

    var body: some View {
        Group {
            if model.workspaceReady {
                workspace
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(L10n.string("navigation.restoringWorkspace"))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L10n.string("navigation.restoringWorkspace"))
            }
        }
        .overlay(alignment: .bottom) {
            ToastBanner(store: model.toasts)
        }
        .onExitCommand { model.cancelActiveWork() }
        .id(model.language.language)
        .onChange(of: model.composer.snapshot) { _, _ in model.schedulePersist() }
        .task { claimCloseTabShortcut() }
        .background(QuestionMarkShortcut(model: model))
        .onChange(of: model.providers.selectedProviderId) { _, _ in model.schedulePersist() }
        .onChange(of: model.providers.selectedModelId) { _, _ in model.schedulePersist() }
        .onChange(of: model.environments.selectedEnvironmentId) { _, _ in
            model.schedulePersist()
            model.evalError = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.persistActiveTab() }
        }
    }

    private var workspace: some View {
        NavigationSplitView {
            SidebarView(model: model)
        } detail: {
            VStack(spacing: 0) {
                toolbar
                Divider()
                requestBanner
                if model.compatibilityPreviewWarnings.isEmpty {
                    FirstRunChecklist(model: model)
                }
                if model.ui.mainView == .eval {
                    EvalView(model: model)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    HSplitView {
                        ComposerView(model: model)
                            .frame(minWidth: 280)
                        ResponseView(model: model)
                            .frame(minWidth: 280)
                    }
                }
            }
        }
        .sheet(isPresented: $model.ui.settingsOpen) {
            SettingsView(model: model)
                .frame(minWidth: 900, idealWidth: 1040, minHeight: 560, idealHeight: 640)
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
        .sheet(isPresented: $model.showSaveDialog) {
            SaveRequestSheet(model: model)
        }
        .sheet(isPresented: $model.showEvalSaveDialog) {
            SaveEvalRunSheet(model: model)
        }
        .sheet(isPresented: $model.environmentPreviewOpen) {
            EnvironmentPreviewSheet(model: model)
        }
        .alert(model.namePrompt.map { L10n.string($0.titleKey) } ?? "", isPresented: namePromptPresented) {
            TextField(
                model.namePrompt.map { L10n.string($0.placeholderKey) } ?? L10n.string("common.name"),
                text: $model.nameDraft)
            Button(L10n.string("common.cancel"), role: .cancel) { model.namePrompt = nil }
            Button(model.namePrompt.map { L10n.string($0.submitKey) } ?? L10n.string("common.save")) {
                // Alert dismissal clears `namePrompt` before a deferred task runs, so capture both values now.
                guard let prompt = model.namePrompt else { return }
                let name = model.nameDraft
                Task { await model.applyNamePrompt(prompt, name: name) }
            }
        }
        .alert(
            model.discardTitle,
            isPresented: Binding(
                get: { model.discardAction != nil },
                set: { if !$0 { model.discardAction = nil } }
            )
        ) {
            Button(L10n.string("common.cancel"), role: .cancel) { model.discardAction = nil }
            Button(L10n.string("common.discard"), role: .destructive) { model.confirmDiscard() }
        } message: {
            Text(model.discardDescription)
        }
    }

    private var environmentPreviewHasMissingVariables: Bool {
        let composer = model.workspaceComposer
        return !buildEnvironmentPreview(
            messages: composer.messages, systemPrompt: composer.snapshot.systemPrompt,
            customHeaders: composer.snapshot.customHeaders, environment: model.environments.selectedEnvironment
        ).missingVariables.isEmpty
    }

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Picker("", selection: $model.ui.mainView) {
                    Text(L10n.string("navigation.request")).tag(MainView.request)
                        .help(L10n.string("navigation.requestViewDescription"))
                    Text(L10n.string("navigation.eval")).tag(MainView.eval)
                        .help(L10n.string("navigation.evalViewDescription"))
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 136)
                .help(
                    model.ui.mainView == .eval
                        ? L10n.string("navigation.evalViewDescription")
                        : L10n.string("navigation.requestViewDescription"))

                if model.ui.mainView != .eval, model.tabs.tabs.count > 1 {
                    requestTabStrip
                } else {
                    Spacer(minLength: 0)
                }

                Button(
                    L10n.string(
                        model.ui.mainView == .eval ? "eval.saveCurrentRun" : "collections.saveCurrentRequest")
                ) {
                    if model.ui.mainView == .eval { model.beginSaveEvalRun() } else { model.beginSaveRequest() }
                }
                .disabled(model.ui.mainView == .eval ? !model.canSaveCurrentEvalRun : !model.canSaveCurrentRequest)
                .layoutPriority(1)
                Button {
                    model.ui.settingsOpen = true
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel(L10n.string("settings.title"))
                .help(L10n.string("settings.title"))
                .layoutPriority(1)
            }

            HStack(spacing: 8) {
                toolbarMenu(
                    title: selectedProviderName, accessibility: L10n.string("request.selectProvider"),
                    help: L10n.string("request.selectProvider"), width: 120
                ) {
                    ForEach(sortProvidersByName(model.providers.providers)) { provider in
                        Button(provider.name) {
                            Task { try? await model.providers.selectProvider(provider.id) }
                        }
                    }
                    Divider()
                    Button(L10n.string("request.addProvider")) {
                        model.ui.setSettingsOpen(true, page: .providers)
                    }
                }

                toolbarMenu(
                    title: selectedModelName, accessibility: L10n.string("request.selectModel"), width: 180
                ) {
                    let models = model.providers.selectedProvider?.models ?? []
                    if models.isEmpty {
                        Text(L10n.string("request.noModelsAvailable"))
                    }
                    ForEach(models) { item in
                        Button(item.displayName.isEmpty ? item.id : item.displayName) {
                            Task { try? await model.providers.selectModel(item.id) }
                        }
                    }
                    if model.providers.selectedProvider != nil {
                        Divider()
                        Button(L10n.string("request.browseModels")) {
                            model.ui.openModelMarket(providerId: model.providers.selectedProviderId)
                        }
                    }
                }

                toolbarMenu(
                    title: selectedEnvironmentName, accessibility: L10n.string("environments.select"),
                    help: L10n.string("environments.select"), width: 120
                ) {
                    Button("—") { model.environments.selectEnvironment(nil) }
                    if model.environments.environments.isEmpty {
                        Button(L10n.string("environments.noneAvailable")) {}
                            .disabled(true)
                    }
                    ForEach(model.environments.environments) { environment in
                        Button(environment.name) { model.environments.selectEnvironment(environment.id) }
                    }
                    Divider()
                    Button(L10n.string("environments.manage")) {
                        model.ui.setSettingsOpen(true, page: .environments)
                    }
                }

                Button {
                    model.environmentPreviewOpen = true
                } label: {
                    Image(systemName: "eye")
                        .foregroundStyle(environmentPreviewHasMissingVariables ? Color.orange : Color.primary)
                }
                .help(L10n.string("environments.previewTooltip"))
                .accessibilityLabel(L10n.string("environments.previewTooltip"))

                draftStatusLabel
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var requestBanner: some View {
        let warnings = model.compatibilityPreviewWarnings
        if !warnings.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.string("request.settingsOmitted")).font(.callout.weight(.semibold))
                ForEach(warnings, id: \.self) { warning in
                    Text(warning).font(.caption)
                }
            }
            .foregroundStyle(.orange)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Divider()
        }
    }

    @ViewBuilder
    private var draftStatusLabel: some View {
        if model.hasComposerDraft {
            let key: String = {
                switch model.draftStatus {
                case .saving: "request.draftSaving"
                case .failed: "request.draftError"
                case .saved, .idle: "request.draftSaved"
                }
            }()
            Text(L10n.string(key))
                .font(.caption)
                .foregroundStyle(model.draftStatus == .failed ? Color.red : Color.secondary)
                .help(
                    L10n.string(
                        model.draftStatus == .failed ? "request.draftErrorTitle" : "request.draftSavedTitle"))
        }
    }

    private var selectedProviderName: String {
        model.providers.selectedProvider?.name ?? L10n.string("request.provider")
    }

    private func tabLabel(_ tab: RequestTab) -> String {
        if tab.id == model.tabs.activeTabId { return requestTabLabel(model.composer.messages) }
        return requestTabLabel(tab.composer.messages)
    }

    private var requestTabStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(model.tabs.tabs) { tab in
                        let label = tabLabel(tab)
                        let isActive = tab.id == model.tabs.activeTabId
                        HStack(spacing: 2) {
                            Button(label) {
                                model.selectTab(tab.id)
                                focusedTabID = tab.id
                            }
                            .buttonStyle(.bordered)
                            .tint(isActive ? .accentColor : .secondary)
                            .focusable(isActive)
                            .focused($focusedTabID, equals: tab.id)
                            .accessibilityAddTraits(isActive ? .isSelected : [])
                            .onMoveCommand { direction in
                                switch direction {
                                case .left: _ = moveTabFocus(.left)
                                case .right: _ = moveTabFocus(.right)
                                default: break
                                }
                            }
                            .onKeyPress(.leftArrow) { moveTabFocus(.left) }
                            .onKeyPress(.rightArrow) { moveTabFocus(.right) }
                            .onKeyPress(.home) { moveTabFocus(.home) }
                            .onKeyPress(.end) { moveTabFocus(.end) }
                            Button {
                                model.requestCloseTab(tab.id)
                            } label: {
                                Image(systemName: "xmark")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(L10n.string("navigation.closeTabNamed", ["label": label]))
                            .help(L10n.string("navigation.closeTabNamed", ["label": label]))
                        }
                        .id(tab.id)
                        .contextMenu {
                            Button(L10n.string("common.delete")) { model.requestCloseTab(tab.id) }
                        }
                    }
                    Button {
                        model.addTab()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(L10n.string("navigation.newTab"))
                    .help(L10n.string("navigation.newTab"))
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L10n.string("navigation.requestTabs"))
            .background(
                TabListKeyMonitor { key in
                    guard !model.modalPresented, !Self.textInputIsFocused else { return false }
                    _ = moveTabFocus(key)
                    return true
                }
            )
            .onChange(of: model.tabs.activeTabId) { _, id in
                proxy.scrollTo(id, anchor: .center)
            }
        }
        .frame(minWidth: 64, maxWidth: .infinity)
        .layoutPriority(-1)
    }

    private static var textInputIsFocused: Bool {
        let responder = NSApp.keyWindow?.firstResponder
        return responder is NSTextView || responder is NSTextField
    }

    private func moveTabFocus(_ key: RequestTabListKey) -> KeyPress.Result {
        guard let current = model.tabs.tabs.firstIndex(where: { $0.id == model.tabs.activeTabId }),
            let next = nextRequestTabIndex(current: current, count: model.tabs.tabs.count, key: key)
        else { return .ignored }
        let nextID = model.tabs.tabs[next].id
        if nextID != model.tabs.activeTabId {
            model.preserveTabKeyboardFocus = true
            model.selectTab(nextID)
        }
        guard model.tabs.activeTabId == nextID else {
            model.preserveTabKeyboardFocus = false
            return .handled
        }
        focusedTabID = nextID
        DispatchQueue.main.async {
            focusedTabID = nextID
            model.preserveTabKeyboardFocus = false
        }
        return .handled
    }

    private var selectedModelName: String {
        guard let item = model.providers.selectedModel else { return L10n.string("request.model") }
        return item.displayName.isEmpty ? item.id : item.displayName
    }

    private var selectedEnvironmentName: String {
        guard let id = model.environments.selectedEnvironmentId,
            let environment = model.environments.environments.first(where: { $0.id == id })
        else { return L10n.string("environments.environment") }
        return environment.name
    }

    private func toolbarMenu<Content: View>(
        title: String, accessibility: String, help: String? = nil, width: CGFloat,
        @ViewBuilder content: () -> Content
    ) -> some View {
        Menu(content: content) {
            Text(title)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: width, alignment: .leading)
        }
        .menuStyle(.borderlessButton)
        .frame(width: width + 6)
        .clipped()
        .accessibilityLabel(accessibility)
        .help(help ?? title)
    }

    private var namePromptPresented: Binding<Bool> {
        Binding(get: { model.namePrompt != nil }, set: { if !$0 { model.namePrompt = nil } })
    }

    /// File > Close owns Command-W by default, which would close the window instead of the request tab.
    private func claimCloseTabShortcut() {
        DispatchQueue.main.async {
            guard let menus = NSApp.mainMenu?.items else { return }
            for menuItem in menus {
                guard let submenu = menuItem.submenu else { continue }
                let closesWindow = submenu.items.contains { $0.action == #selector(NSWindow.performClose(_:)) }
                guard closesWindow else { continue }
                for item in submenu.items where item.keyEquivalent.lowercased() == "w" {
                    item.keyEquivalent = ""
                }
            }
        }
    }
}

/// SwiftUI buttons do not deliver arrow, Home, and End keys on macOS, so the tab strip listens locally.
private struct TabListKeyMonitor: NSViewRepresentable {
    var onKey: (RequestTabListKey) -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        context.coordinator.install()
        return NSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onKey = onKey
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    final class Coordinator {
        var onKey: (RequestTabListKey) -> Bool = { _ in false }
        private var monitor: Any?

        func install() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                let blocked: NSEvent.ModifierFlags = [.command, .option, .control]
                guard event.modifierFlags.intersection(blocked).isEmpty else { return event }
                let key: RequestTabListKey?
                switch event.keyCode {
                case 123: key = .left
                case 124: key = .right
                case 115: key = .home
                case 119: key = .end
                default: key = nil
                }
                guard let key, self.onKey(key) else { return event }
                return nil
            }
        }

        func remove() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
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
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(toast.duration))
                        store.remove(toast.id)
                    }
            }
        }
        .padding()
    }
}
