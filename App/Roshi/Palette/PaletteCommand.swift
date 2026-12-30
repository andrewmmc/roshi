import RoshiKit
import SwiftUI

struct PaletteCommand: Identifiable {
    enum Group: String, CaseIterable, Identifiable {
        case actions = "navigation.groupActions"
        case navigation = "navigation.groupNavigation"
        case providers = "navigation.groupProviders"
        case models = "navigation.groupModels"

        var id: String { rawValue }
        var title: String { L10n.string(rawValue) }
    }

    var id: String
    var group: Group
    var label: String
    var keywords: [String]
    var shortcut: String?
    var disabledReason: String?
    var action: () -> Void

    var isEnabled: Bool { disabledReason == nil }

    func matches(_ query: String) -> Bool {
        ([label, group.title] + keywords).contains { $0.lowercased().contains(query) }
    }
}

extension AppModel {
    var paletteCommands: [PaletteCommand] {
        runCommands + (isEvalView ? [] : tabCommands) + outputCommands + navigationCommands + providerCommands
            + modelCommands
    }

    private var isEvalView: Bool { ui.mainView == .eval }

    private var runCommands: [PaletteCommand] {
        let isBusy = isEvalView ? isEvalBusy : response.isLoading
        return [
            PaletteCommand(
                id: "send", group: .actions,
                label: L10n.string(isEvalView ? "navigation.cmdRunEval" : "navigation.cmdSendRequest"),
                keywords: ["run", "execute", "submit", "prompt"], shortcut: "⌘↵", disabledReason: runDisabledReason
            ) { self.isEvalView ? self.runEval() : self.send() },
            PaletteCommand(
                id: "cancel", group: .actions,
                label: L10n.string(isEvalView ? "navigation.cmdStopEval" : "navigation.cmdStopRequest"),
                keywords: ["cancel", "abort", "interrupt"], shortcut: "Esc",
                disabledReason: isBusy
                    ? nil
                    : L10n.string(isEvalView ? "navigation.cmdNoEvalRunning" : "navigation.cmdNoRequestRunning")
            ) { self.isEvalView ? self.cancelEval() : self.cancelSend() },
            PaletteCommand(
                id: "new-request", group: .actions,
                label: L10n.string(isEvalView ? "navigation.cmdNewEval" : "navigation.cmdNewRequest"),
                keywords: ["clear", "reset", "fresh"], shortcut: "⌘⇧N",
                disabledReason: isEvalBusy || response.isLoading ? L10n.string("navigation.cmdTaskBusy") : nil
            ) { self.requestNewRequest() },
        ]
    }

    private var runDisabledReason: String? {
        if isEvalView {
            if isEvalBusy { return L10n.string("navigation.cmdEvalRunning") }
            return evalRunners.isEmpty ? L10n.string("navigation.cmdNeedRunner") : nil
        }
        return response.isLoading ? L10n.string("navigation.cmdRequestRunning") : sendDisabledReason
    }

    private var tabCommands: [PaletteCommand] {
        let busy = response.isLoading ? L10n.string("navigation.cmdTabBusy") : nil
        let limit =
            tabs.tabs.count >= maxRequestTabs
            ? L10n.string("navigation.cmdTabLimit", ["count": String(maxRequestTabs)]) : nil
        let lastTab = tabs.tabs.count <= 1 ? L10n.string("navigation.cmdMinOneTab") : nil
        return [
            PaletteCommand(
                id: "new-tab", group: .actions, label: L10n.string("navigation.cmdNewTab"),
                keywords: ["create", "request", "workspace"], shortcut: "⌘T", disabledReason: busy ?? limit
            ) { self.addTab() },
            PaletteCommand(
                id: "duplicate-tab", group: .actions, label: L10n.string("navigation.cmdDuplicateTab"),
                keywords: ["copy", "clone", "request"], shortcut: "⌘⇧D", disabledReason: busy ?? limit
            ) { self.duplicateTab() },
            PaletteCommand(
                id: "close-tab", group: .actions, label: L10n.string("navigation.cmdCloseTab"),
                keywords: ["remove", "dismiss", "request"], shortcut: "⌘W", disabledReason: busy ?? lastTab
            ) { self.closeActiveTab(fromPalette: true) },
        ]
    }

    private var outputCommands: [PaletteCommand] {
        let output =
            isEvalView
            ? evalRunners.compactMap { evalResults[$0.id]?.content }.joined()
            : response.response?.content ?? response.streamingContent
        let hasOutput = !output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return [
            PaletteCommand(
                id: "toggle-theme", group: .actions, label: L10n.string("navigation.cmdToggleTheme"),
                keywords: ["dark", "light", "appearance", "color"], shortcut: "⌥T"
            ) { self.toggleTheme() },
            PaletteCommand(
                id: "copy-response", group: .actions,
                label: L10n.string(isEvalView ? "navigation.cmdCopyResults" : "navigation.cmdCopyResponse"),
                keywords: ["clipboard", "output", "result"], shortcut: "⌥C",
                disabledReason: hasOutput ? nil : L10n.string("navigation.cmdNoResponseToCopy")
            ) { self.copyActiveResponse() },
        ]
    }

    private var navigationCommands: [PaletteCommand] {
        let searchHistory = PaletteCommand(
            id: "focus-history", group: .navigation, label: L10n.string("navigation.cmdSearchHistory"),
            keywords: ["find", "requests", "recent"], shortcut: "⌘P"
        ) { self.focusHistorySearch() }
        return (isEvalView ? [] : [searchHistory]) + [
            PaletteCommand(
                id: "settings-general", group: .navigation, label: L10n.string("navigation.cmdSettingsGeneral"),
                keywords: ["preferences", "theme", "reset"], shortcut: "⌘⇧,"
            ) { self.ui.setSettingsOpen(true, page: .general) },
            PaletteCommand(
                id: "settings-providers", group: .navigation, label: L10n.string("navigation.cmdSettingsProviders"),
                keywords: ["api key", "credentials", "endpoint", "connection"]
            ) { self.ui.setSettingsOpen(true, page: .providers) },
            PaletteCommand(
                id: "settings-environments", group: .navigation,
                label: L10n.string("navigation.cmdSettingsEnvironments"),
                keywords: ["variables", "secrets", "template"]
            ) { self.ui.setSettingsOpen(true, page: .environments) },
            PaletteCommand(
                id: "settings-models", group: .navigation, label: L10n.string("navigation.cmdSettingsModels"),
                keywords: ["catalog", "market", "add model"]
            ) { self.ui.openModelMarket() },
            PaletteCommand(
                id: "show-shortcuts", group: .navigation, label: L10n.string("navigation.keyboardShortcuts"),
                keywords: ["keys", "hotkeys", "help"], shortcut: "?"
            ) { self.ui.shortcutsOpen = true },
            PaletteCommand(
                id: "about", group: .navigation, label: L10n.string("about.title"),
                keywords: ["version", "info", "help"]
            ) { self.ui.aboutOpen = true },
        ]
    }

    private var providerCommands: [PaletteCommand] {
        providers.providers.map { provider in
            PaletteCommand(
                id: "switch-provider-\(provider.id)", group: .providers,
                label: L10n.string("navigation.cmdSwitchProvider", ["name": provider.name]),
                keywords: ["provider", "connection", "api"]
            ) { Task { try? await self.providers.selectProvider(provider.id) } }
        }
    }

    private var modelCommands: [PaletteCommand] {
        (providers.selectedProvider?.models ?? []).map { item in
            PaletteCommand(
                id: "select-model-\(item.id)", group: .models,
                label: L10n.string("navigation.cmdSelectModel", ["name": item.menuTitle]), keywords: ["model", item.id]
            ) { Task { try? await self.providers.selectModel(item.id) } }
        }
    }
}
