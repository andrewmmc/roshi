import AppKit
import RoshiKit
import SwiftUI

extension AppModel {
    func paletteCommands() -> [PaletteCommand] {
        let isEval = ui.mainView == .eval
        let sendDisabled: String?
        if isEval {
            if evalRunning {
                sendDisabled = L10n.string("navigation.cmdEvalRunning")
            } else if evalRunners.isEmpty {
                sendDisabled = L10n.string("navigation.cmdNeedRunner")
            } else {
                sendDisabled = nil
            }
        } else if response.isLoading {
            sendDisabled = L10n.string("navigation.cmdRequestRunning")
        } else if providers.selectedProvider == nil {
            sendDisabled = L10n.string("request.selectAProvider")
        } else if providers.selectedModelId == nil {
            sendDisabled = L10n.string("request.selectAModel")
        } else if providers.selectedProvider?.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
            sendDisabled = L10n.string("request.addApiKey")
        } else {
            sendDisabled = nil
        }

        let cancelDisabled: String?
        if isEval {
            cancelDisabled = evalRunning ? nil : L10n.string("navigation.cmdNoEvalRunning")
        } else {
            cancelDisabled = response.isLoading ? nil : L10n.string("navigation.cmdNoRequestRunning")
        }

        let responseText: String
        if isEval {
            responseText = evalRunners.compactMap { evalResults[$0.id]?.content }.joined()
        } else {
            responseText = response.response?.content ?? response.streamingContent
        }

        let tabLimit =
            tabs.tabs.count >= maxRequestTabs
            ? L10n.string("navigation.cmdTabLimit", ["count": String(maxRequestTabs)]) : nil
        let tabBusy = response.isLoading ? L10n.string("navigation.cmdTabBusy") : nil

        var commands: [PaletteCommand] = [
            PaletteCommand(
                id: "send",
                label: L10n.string(isEval ? "navigation.cmdRunEval" : "navigation.cmdSendRequest"),
                group: L10n.string("navigation.groupActions"), keywords: ["run", "execute", "submit", "prompt"],
                shortcut: "⌘↵", disabledReason: sendDisabled
            ) { if isEval { self.runEval() } else { self.send() } },
            PaletteCommand(
                id: "cancel",
                label: L10n.string(isEval ? "navigation.cmdStopEval" : "navigation.cmdStopRequest"),
                group: L10n.string("navigation.groupActions"), keywords: ["cancel", "abort", "interrupt"],
                shortcut: "Esc", disabledReason: cancelDisabled
            ) { if isEval { self.cancelEval() } else { self.cancelSend() } },
            PaletteCommand(
                id: "new-request",
                label: L10n.string(isEval ? "navigation.cmdNewEval" : "navigation.cmdNewRequest"),
                group: L10n.string("navigation.groupActions"), keywords: ["clear", "reset", "fresh"], shortcut: "⌘⇧N",
                disabledReason: (evalRunning || response.isLoading) ? L10n.string("navigation.cmdTaskBusy") : nil
            ) { self.newRequest() },
        ]

        if !isEval {
            commands += [
                PaletteCommand(
                    id: "new-tab", label: L10n.string("navigation.cmdNewTab"),
                    group: L10n.string("navigation.groupActions"), keywords: ["create", "request", "workspace"],
                    shortcut: "⌘T", disabledReason: tabBusy ?? tabLimit
                ) { self.addTab() },
                PaletteCommand(
                    id: "duplicate-tab", label: L10n.string("navigation.cmdDuplicateTab"),
                    group: L10n.string("navigation.groupActions"), keywords: ["copy", "clone", "request"],
                    shortcut: "⌘⇧D", disabledReason: tabBusy ?? tabLimit
                ) { self.duplicateTab() },
                PaletteCommand(
                    id: "close-tab", label: L10n.string("navigation.cmdCloseTab"),
                    group: L10n.string("navigation.groupActions"), keywords: ["remove", "dismiss", "request"],
                    shortcut: "⌘W",
                    disabledReason: tabBusy
                        ?? (tabs.tabs.count <= 1 ? L10n.string("navigation.cmdMinOneTab") : nil)
                ) { self.closeActiveTab() },
                PaletteCommand(
                    id: "focus-history", label: L10n.string("navigation.cmdSearchHistory"),
                    group: L10n.string("navigation.groupNavigation"), keywords: ["find", "requests", "recent"],
                    shortcut: "⌘P", disabledReason: nil
                ) {
                    self.ui.openSidebarSection(.history)
                    self.ui.historySearchFocusGen += 1
                },
            ]
        }

        commands += [
            PaletteCommand(
                id: "toggle-theme", label: L10n.string("navigation.cmdToggleTheme"),
                group: L10n.string("navigation.groupActions"), keywords: ["dark", "light", "appearance", "color"],
                shortcut: "⌥T", disabledReason: nil
            ) { self.toggleTheme() },
            PaletteCommand(
                id: "copy-response",
                label: L10n.string(isEval ? "navigation.cmdCopyResults" : "navigation.cmdCopyResponse"),
                group: L10n.string("navigation.groupActions"), keywords: ["clipboard", "output", "result"],
                shortcut: "⌥C",
                disabledReason: responseText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? L10n.string("navigation.cmdNoResponseToCopy") : nil
            ) { self.copyActiveResponse() },
            PaletteCommand(
                id: "settings-general", label: L10n.string("navigation.cmdSettingsGeneral"),
                group: L10n.string("navigation.groupNavigation"), keywords: ["preferences", "theme", "reset"],
                shortcut: "⌘⇧,", disabledReason: nil
            ) { self.ui.setSettingsOpen(true, page: .general) },
            PaletteCommand(
                id: "settings-providers", label: L10n.string("navigation.cmdSettingsProviders"),
                group: L10n.string("navigation.groupNavigation"),
                keywords: ["api key", "credentials", "endpoint", "connection"], shortcut: nil, disabledReason: nil
            ) { self.ui.setSettingsOpen(true, page: .providers) },
            PaletteCommand(
                id: "settings-environments", label: L10n.string("navigation.cmdSettingsEnvironments"),
                group: L10n.string("navigation.groupNavigation"), keywords: ["variables", "secrets", "template"],
                shortcut: nil, disabledReason: nil
            ) { self.ui.setSettingsOpen(true, page: .environments) },
            PaletteCommand(
                id: "settings-models", label: L10n.string("navigation.cmdSettingsModels"),
                group: L10n.string("navigation.groupNavigation"), keywords: ["catalog", "market", "add model"],
                shortcut: nil, disabledReason: nil
            ) { self.ui.openModelMarket() },
            PaletteCommand(
                id: "show-shortcuts", label: L10n.string("navigation.keyboardShortcuts"),
                group: L10n.string("navigation.groupNavigation"), keywords: ["keys", "hotkeys", "help"], shortcut: "?",
                disabledReason: nil
            ) { self.ui.shortcutsOpen = true },
            PaletteCommand(
                id: "about", label: L10n.string("about.title"), group: L10n.string("navigation.groupNavigation"),
                keywords: ["version", "info", "help"], shortcut: nil, disabledReason: nil
            ) { self.ui.aboutOpen = true },
        ]

        for provider in providers.providers {
            commands.append(
                PaletteCommand(
                    id: "switch-provider-\(provider.id)",
                    label: L10n.string("navigation.cmdSwitchProvider", ["name": provider.name]),
                    group: L10n.string("navigation.groupProviders"),
                    keywords: ["provider", "connection", "api", provider.name], shortcut: nil, disabledReason: nil
                ) { Task { try? await self.providers.selectProvider(provider.id) } })
        }

        if let provider = providers.selectedProvider {
            for item in provider.models {
                let name = item.displayName.isEmpty ? item.id : item.displayName
                commands.append(
                    PaletteCommand(
                        id: "select-model-\(item.id)",
                        label: L10n.string("navigation.cmdSelectModel", ["name": name]),
                        group: L10n.string("navigation.groupModels"), keywords: ["model", item.id, name],
                        shortcut: nil, disabledReason: nil
                    ) { Task { try? await self.providers.selectModel(item.id) } })
            }
        }

        return commands
    }
}
