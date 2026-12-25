import AppKit
import RoshiKit
import SwiftUI

struct ContentView: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.scenePhase) private var scenePhase
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @FocusState private var focusedTabID: String?
    @State private var tabStripKeyboard = TabStripKeyboardScope()
    @StateObject private var menus = RoshiMenuPresenter()

    private var themeScheme: ColorScheme { roshiColorScheme(for: model.theme.theme) }

    var body: some View {
        Group {
            if model.workspaceReady {
                workspace
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(L10n.string("navigation.restoringWorkspace"))
                        .roshiMuted()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L10n.string("navigation.restoringWorkspace"))
            }
        }
        .overlay(alignment: .bottom) {
            ToastBanner(store: model.toasts)
        }
        .overlay {
            if overlayPresented {
                presentedOverlays
            }
        }
        .overlay {
            RoshiMenuHost(menus: menus)
        }
        .environmentObject(menus)
        .onChange(of: overlayPresented) { _, presented in
            if presented { menus.close() }
        }
        .onExitCommand {
            if menus.isOpen {
                menus.close()
                return
            }
            if dismissPresentedOverlay() { return }
            model.cancelActiveWork()
        }
        .id(model.language.language)
        .onChange(of: model.composer.snapshot) { _, _ in model.schedulePersist() }
        .task { claimCloseTabShortcut() }
        .background(QuestionMarkShortcut(model: model))
        .roshiCanvas()
        .background(RoshiWindowChrome(scheme: themeScheme))
        .toolbarBackground(RoshiTheme.background(themeScheme), for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .onAppear { applyRoshiWindowChrome(themeScheme) }
        .background(RoshiHideScrollers())
        .onChange(of: model.theme.theme) { _, _ in applyRoshiWindowChrome(themeScheme) }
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
        // A flush row keeps the original edge-to-edge sidebar. NavigationSplitView
        // insets that column as a rounded card, and HSplitView ignores the original width.
        HStack(spacing: 0) {
            if !model.ui.sidebarCollapsed {
                SidebarView(model: model)
                    .frame(width: 280)
                RoshiHairline(axis: .vertical)
            }
            VStack(spacing: 0) {
                toolbar
                RoshiHairline()
                requestBanner
                if model.ui.mainView != .eval, model.compatibilityPreviewWarnings.isEmpty {
                    FirstRunChecklist(model: model)
                }
                if model.ui.mainView == .eval {
                    EvalView(model: model)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    RoshiSplitView(defaultFraction: 0.40, minTop: 220, minBottom: 180) {
                        ComposerView(model: model)
                    } bottom: {
                        ResponseView(model: model)
                    }
                }
            }
            .frame(minWidth: 640, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var overlayPresented: Bool {
        model.ui.settingsOpen || model.ui.commandPaletteOpen || model.ui.shortcutsOpen || model.ui.aboutOpen
            || model.historyFiltersOpen || model.showSaveDialog || model.showEvalSaveDialog
            || model.environmentPreviewOpen || model.namePrompt != nil || model.discardAction != nil
            || model.windowConfirm != nil
    }

    @ViewBuilder
    private var presentedOverlays: some View {
        ZStack {
            if model.ui.settingsOpen {
                SettingsView(model: model)
            }
            if model.historyFiltersOpen {
                RoshiSideSheet(width: 320, onDismiss: { model.historyFiltersOpen = false }) {
                    HistoryFiltersSheet(model: model)
                }
            }
            if model.environmentPreviewOpen {
                RoshiSideSheet(width: 448, onDismiss: { model.environmentPreviewOpen = false }) {
                    EnvironmentPreviewSheet(model: model)
                }
            }
            if model.showSaveDialog {
                RoshiDialogScrim(onDismiss: { model.showSaveDialog = false }, width: 384) {
                    SaveRequestSheet(model: model)
                }
            }
            if model.showEvalSaveDialog {
                RoshiDialogScrim(onDismiss: { model.showEvalSaveDialog = false }, width: 384) {
                    SaveEvalRunSheet(model: model)
                }
            }
            if model.ui.shortcutsOpen {
                RoshiDialogScrim(onDismiss: { model.ui.shortcutsOpen = false }, width: 384) {
                    ShortcutsDialog(model: model)
                }
            }
            if model.ui.aboutOpen {
                RoshiDialogScrim(onDismiss: { model.ui.aboutOpen = false }, width: 384) {
                    AboutDialog(model: model)
                }
            }
            if model.ui.commandPaletteOpen {
                GeometryReader { geo in
                    RoshiDialogScrim(
                        onDismiss: { model.ui.setCommandPaletteOpen(false) },
                        width: 512,
                        alignment: .top,
                        topPadding: geo.size.height * 0.15
                    ) {
                        CommandPaletteView(model: model)
                    }
                }
            }
            if model.namePrompt != nil || model.discardAction != nil || model.windowConfirm != nil {
                dialogOverlay
            }
        }
    }

    @discardableResult
    private func dismissPresentedOverlay() -> Bool {
        if dismissPresentedDialog() { return true }
        if model.ui.commandPaletteOpen {
            model.ui.setCommandPaletteOpen(false)
            return true
        }
        if model.ui.shortcutsOpen {
            model.ui.shortcutsOpen = false
            return true
        }
        if model.ui.aboutOpen {
            model.ui.aboutOpen = false
            return true
        }
        if model.showSaveDialog {
            model.showSaveDialog = false
            return true
        }
        if model.showEvalSaveDialog {
            model.showEvalSaveDialog = false
            return true
        }
        if model.historyFiltersOpen {
            model.historyFiltersOpen = false
            return true
        }
        if model.environmentPreviewOpen {
            model.environmentPreviewOpen = false
            return true
        }
        if model.ui.settingsOpen {
            // Settings owns the close path so unsaved environment edits can prompt first.
            NotificationCenter.default.post(name: .roshiCloseSettings, object: nil)
            return true
        }
        return false
    }

    @ViewBuilder
    private var dialogOverlay: some View {
        if model.namePrompt != nil {
            RoshiDialogScrim(onDismiss: { model.namePrompt = nil }) {
                RoshiNamePromptDialog(model: model)
            }
        } else if model.discardAction != nil {
            RoshiDialogScrim(onDismiss: { model.discardAction = nil }) {
                RoshiConfirmDialog(
                    title: model.discardTitle,
                    message: model.discardDescription,
                    confirmTitle: L10n.string("common.discard"),
                    onCancel: { model.discardAction = nil },
                    onConfirm: { model.confirmDiscard() }
                )
            }
        } else if let confirm = model.windowConfirm {
            RoshiDialogScrim(onDismiss: { dismissWindowConfirm() }) {
                RoshiConfirmDialog(
                    title: confirm.title,
                    message: confirm.message,
                    confirmTitle: confirm.confirmTitle,
                    onCancel: { dismissWindowConfirm() },
                    onConfirm: {
                        let action = confirm.onConfirm
                        model.windowConfirm = nil
                        action()
                    }
                )
            }
        }
    }

    @discardableResult
    private func dismissPresentedDialog() -> Bool {
        if model.namePrompt != nil {
            model.namePrompt = nil
            return true
        }
        if model.discardAction != nil {
            model.discardAction = nil
            return true
        }
        if model.windowConfirm != nil {
            dismissWindowConfirm()
            return true
        }
        return false
    }

    private func dismissWindowConfirm() {
        let cancel = model.windowConfirm?.onCancel
        model.windowConfirm = nil
        cancel?()
    }

    private var environmentPreviewHasMissingVariables: Bool {
        let composer = model.workspaceComposer
        return !buildEnvironmentPreview(
            messages: composer.messages, systemPrompt: composer.snapshot.systemPrompt,
            customHeaders: composer.snapshot.customHeaders, environment: model.environments.selectedEnvironment
        ).missingVariables.isEmpty
    }

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.ui.mainView != .eval, model.tabs.tabs.count > 1 {
                requestTabStrip
            }
            HStack(spacing: 8) {
                Button {
                    model.ui.sidebarCollapsed.toggle()
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                }
                .buttonStyle(RoshiGhostIconButtonStyle())
                .help(
                    L10n.string(
                        model.ui.sidebarCollapsed ? "navigation.openSidebar" : "navigation.collapseSidebar")
                )
                .accessibilityLabel(
                    L10n.string(
                        model.ui.sidebarCollapsed ? "navigation.openSidebar" : "navigation.collapseSidebar")
                )
                PillToggle(
                    selection: $model.ui.mainView,
                    options: [
                        (.request, L10n.string("navigation.request")),
                        (.eval, L10n.string("navigation.eval")),
                    ],
                    accessibilityLabel: L10n.string("navigation.request")
                )
                .help(
                    model.ui.mainView == .eval
                        ? L10n.string("navigation.evalViewDescription")
                        : L10n.string("navigation.requestViewDescription"))

                if model.ui.mainView != .eval {
                    toolbarMenu(
                        title: selectedProviderName, accessibility: L10n.string("request.selectProvider"),
                        help: L10n.string("request.selectProvider"), width: 120
                    ) {
                        ForEach(sortProvidersByName(model.providers.providers)) { provider in
                            Button(provider.name) {
                                Task { try? await model.providers.selectProvider(provider.id) }
                            }
                        }
                        RoshiMenuSeparator()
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
                            RoshiMenuSeparator()
                            Button(L10n.string("request.browseModels")) {
                                model.ui.openModelMarket(providerId: model.providers.selectedProviderId)
                            }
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
                    RoshiMenuSeparator()
                    Button(L10n.string("environments.manage")) {
                        model.ui.setSettingsOpen(true, page: .environments)
                    }
                }

                Button {
                    model.environmentPreviewOpen = true
                } label: {
                    Image(systemName: "eye")
                        .foregroundStyle(
                            environmentPreviewHasMissingVariables
                                ? RoshiTheme.warning(colorScheme) : RoshiTheme.mutedForeground(colorScheme))
                }
                .buttonStyle(RoshiGhostIconButtonStyle())
                .help(L10n.string("environments.previewTooltip"))
                .accessibilityLabel(L10n.string("environments.previewTooltip"))

                draftStatusLabel
                Spacer(minLength: 0)
                Button(
                    L10n.string(
                        model.ui.mainView == .eval ? "eval.saveCurrentRun" : "collections.saveCurrentRequest")
                ) {
                    if model.ui.mainView == .eval { model.beginSaveEvalRun() } else { model.beginSaveRequest() }
                }
                .buttonStyle(RoshiQuietButtonStyle())
                .disabled(model.ui.mainView == .eval ? !model.canSaveCurrentEvalRun : !model.canSaveCurrentRequest)
                .layoutPriority(1)
                if model.ui.mainView == .eval {
                    if model.evalRunning || model.evalJudging {
                        Button(L10n.string("eval.stopAll")) { model.cancelEval() }
                            .buttonStyle(RoshiQuietButtonStyle())
                    }
                    Button {
                        model.runEval()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                            Text(L10n.string("eval.runEval"))
                            RoshiShortcutKeys(shortcut: "⌘↵", onPrimary: true)
                        }
                    }
                    .buttonStyle(RoshiPrimaryButtonStyle())
                    .disabled(model.evalRunning || model.evalJudging || model.evalRunners.isEmpty)
                    .help(model.evalRunners.isEmpty ? L10n.string("eval.addRunnerHint") : "")
                    .layoutPriority(1)
                } else {
                    if model.response.isLoading {
                        Button(L10n.string("request.stop")) { model.cancelSend() }
                            .buttonStyle(RoshiQuietButtonStyle())
                    }
                    Button {
                        model.send()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "paperplane.fill")
                            Text(L10n.string("request.send"))
                            RoshiShortcutKeys(shortcut: "⌘↵", onPrimary: true)
                        }
                    }
                    .buttonStyle(RoshiPrimaryButtonStyle())
                    .disabled(model.response.isLoading || model.sendDisabledReason != nil)
                    .help(model.sendDisabledReason ?? L10n.string("request.send"))
                    .layoutPriority(1)
                }
                Button {
                    model.ui.setSettingsOpen(true, page: .general)
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                }
                .buttonStyle(RoshiGhostIconButtonStyle())
                .accessibilityLabel(L10n.string("settings.title"))
                .help(L10n.string("settings.title"))
                .layoutPriority(1)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(RoshiTheme.background(colorScheme))
        }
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
            .foregroundStyle(RoshiTheme.warning(colorScheme))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            RoshiHairline()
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
                .foregroundStyle(
                    model.draftStatus == .failed
                        ? RoshiTheme.destructive(colorScheme) : RoshiTheme.mutedForeground(colorScheme)
                )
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
                HStack(spacing: 0) {
                    ForEach(model.tabs.tabs) { tab in
                        let label = tabLabel(tab)
                        let isActive = tab.id == model.tabs.activeTabId
                        HStack(spacing: 2) {
                            Button(label) {
                                tabStripKeyboard.active = true
                                model.preserveTabKeyboardFocus = true
                                model.selectTab(tab.id)
                                focusedTabID = tab.id
                                DispatchQueue.main.async {
                                    focusedTabID = tab.id
                                    model.preserveTabKeyboardFocus = false
                                }
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: isActive ? .medium : .regular))
                            .foregroundStyle(
                                isActive
                                    ? RoshiTheme.foreground(colorScheme)
                                    : RoshiTheme.mutedForeground(colorScheme)
                            )
                            .lineLimit(1)
                            .padding(.leading, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .focusable(isActive)
                            .focused($focusedTabID, equals: tab.id)
                            .accessibilityAddTraits(isActive ? .isSelected : [])
                            Button {
                                model.requestCloseTab(tab.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.string("navigation.closeTabNamed", ["label": label]))
                            .help(L10n.string("navigation.closeTabNamed", ["label": label]))
                        }
                        .frame(maxWidth: 160, minHeight: 32)
                        .background(isActive ? RoshiTheme.background(colorScheme) : RoshiTheme.sidebar(colorScheme))
                        .overlay(alignment: .trailing) {
                            Rectangle()
                                .fill(RoshiTheme.border(colorScheme))
                                .frame(width: 1)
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
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.string("navigation.newTab"))
                    .help(L10n.string("navigation.newTab"))
                    Spacer(minLength: 0)
                }
                .background(RoshiTheme.sidebar(colorScheme))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(RoshiTheme.border(colorScheme))
                        .frame(height: 1)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(L10n.string("navigation.requestTabs"))
            .background(
                TabListKeyMonitor(scope: tabStripKeyboard) { key in
                    guard tabStripKeyboard.active, !model.modalPresented, !Self.textInputIsFocused
                    else { return false }
                    _ = moveTabFocus(key)
                    return true
                }
            )
            .onChange(of: focusedTabID) { _, id in
                if id != nil { tabStripKeyboard.active = true }
            }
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
        tabStripKeyboard.active = true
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
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        RoshiMenuSelect(title: title, accessibilityLabel: accessibility, expands: false, content: content)
            .frame(width: width, alignment: .leading)
            .help(help ?? title)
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

/// Tracks whether the request tab strip should receive arrow, Home, and End keys.
private final class TabStripKeyboardScope {
    var active = false
}

/// SwiftUI buttons do not deliver arrow, Home, and End keys on macOS, so the tab strip listens locally.
/// Those keys stay with the tab strip only after a tab is focused or clicked, matching the web tab list.
private struct TabListKeyMonitor: NSViewRepresentable {
    var scope: TabStripKeyboardScope
    var onKey: (RequestTabListKey) -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.scope = scope
        context.coordinator.install()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.view = nsView
        context.coordinator.scope = scope
        context.coordinator.onKey = onKey
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    @MainActor
    final class Coordinator {
        var onKey: (RequestTabListKey) -> Bool = { _ in false }
        var scope: TabStripKeyboardScope?
        weak var view: NSView?
        private var keyMonitor: Any?
        private var mouseMonitor: Any?

        func install() {
            guard keyMonitor == nil else { return }
            mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                let windowNumber = event.windowNumber
                let location = event.locationInWindow
                MainActor.assumeIsolated {
                    self?.noteMouseDown(windowNumber: windowNumber, location: location)
                }
                return event
            }
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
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
            if let keyMonitor {
                NSEvent.removeMonitor(keyMonitor)
                self.keyMonitor = nil
            }
            if let mouseMonitor {
                NSEvent.removeMonitor(mouseMonitor)
                self.mouseMonitor = nil
            }
        }

        private func noteMouseDown(windowNumber: Int, location: NSPoint) {
            guard let scope, let view else { return }
            guard let window = view.window, window.windowNumber == windowNumber else {
                scope.active = false
                return
            }
            let point = view.convert(location, from: nil)
            scope.active = view.bounds.contains(point)
        }
    }
}

struct ToastBanner: View {
    var store: ToastStore
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack {
            ForEach(store.toasts) { toast in
                Text(toast.message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(RoshiTheme.background(colorScheme))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        RoshiTheme.foreground(colorScheme),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .shadow(color: Color.black.opacity(0.16), radius: 12, y: 4)
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(toast.duration))
                        store.remove(toast.id)
                    }
            }
        }
        .padding()
    }
}
