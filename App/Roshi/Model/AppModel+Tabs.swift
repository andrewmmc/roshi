import Foundation
import RoshiKit

extension AppModel {
    func tabHasStoredWork(_ id: String) -> Bool {
        let snapshot: ComposerSnapshot
        if id == tabs.activeTabId {
            snapshot = composer.snapshot
            if response.response != nil || response.error != nil || !response.streamingContent.isEmpty
                || response.rawResponse != nil
            {
                return true
            }
        } else if let tab = tabs.tabs.first(where: { $0.id == id }) {
            snapshot = tab.composer
            let stored = tab.response
            if stored.response != nil || stored.error != nil || !stored.streamingContent.isEmpty
                || stored.rawResponse != nil
            {
                return true
            }
        } else {
            return false
        }
        if !snapshot.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if snapshot.messages.contains(where: {
            !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.hasAttachments
        }) {
            return true
        }
        return snapshot.customHeaders.contains {
            !$0.key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    func addTab() {
        guard workspaceReady else { return }
        switch requestTabOpenBlock(tabCount: tabs.tabs.count, isLoading: response.isLoading) {
        case .limit:
            toasts.show(L10n.string("request.maxTabsReached", ["count": String(maxRequestTabs)]))
            return
        case .running:
            toasts.show(L10n.string("request.newTabWhileRunning"))
            return
        case nil:
            break
        }
        persistActiveTab()
        guard tabs.addTab(composer: .initial(), selection: currentSelection()) != nil else {
            toasts.show(L10n.string("request.maxTabsReached", ["count": String(maxRequestTabs)]))
            return
        }
        composer.reset()
        response.reset()
    }

    func selectTab(_ id: String) {
        guard id != tabs.activeTabId else { return }
        if response.isLoading {
            toasts.show(L10n.string("request.switchTabWhileRunning"))
            return
        }
        persistActiveTab()
        tabs.select(id)
        if let tab = tabs.activeTab {
            composer.apply(tab.composer)
            restoreSelection(tab.selection)
            response.apply(tab.response)
        }
    }

    func closeTab(_ id: String) {
        let closingActive = tabs.activeTabId == id
        tabs.close(id)
        guard closingActive, let tab = tabs.activeTab else { return }
        composer.apply(tab.composer)
        restoreSelection(tab.selection)
        response.apply(tab.response)
    }

    func requestCloseTab(_ id: String, fromPalette: Bool = false) {
        if tabs.tabs.count <= 1 {
            toasts.show(L10n.string("navigation.cmdMinOneTab"))
            return
        }
        if id == tabs.activeTabId && response.isLoading {
            toasts.show(L10n.string("request.closeTabWhileRunning"))
            return
        }
        if tabHasStoredWork(id) {
            closeTabFromPalette = fromPalette
            discardAction = .closeTab(id)
            return
        }
        closeTab(id)
    }

    func closeActiveTab(fromPalette: Bool = false) {
        guard workspaceReady else { return }
        guard let id = tabs.activeTab?.id else { return }
        requestCloseTab(id, fromPalette: fromPalette)
    }

    func duplicateTab() {
        guard workspaceReady else { return }
        switch requestTabOpenBlock(tabCount: tabs.tabs.count, isLoading: response.isLoading) {
        case .limit:
            toasts.show(L10n.string("request.maxTabsReached", ["count": String(maxRequestTabs)]))
            return
        case .running:
            toasts.show(L10n.string("request.duplicateTabWhileRunning"))
            return
        case nil:
            break
        }
        persistActiveTab()
        guard tabs.duplicateActive() != nil else {
            toasts.show(L10n.string("request.maxTabsReached", ["count": String(maxRequestTabs)]))
            return
        }
        if let tab = tabs.activeTab {
            composer.apply(tab.composer)
            restoreSelection(tab.selection)
            response.apply(tab.response)
        }
    }

    func selectAdjacentTab(_ delta: Int) {
        if response.isLoading {
            toasts.show(L10n.string("request.switchTabWhileRunning"))
            return
        }
        let previous = tabs.activeTabId
        persistActiveTab()
        tabs.selectAdjacent(delta)
        guard tabs.activeTabId != previous, let tab = tabs.activeTab else { return }
        composer.apply(tab.composer)
        restoreSelection(tab.selection)
        response.apply(tab.response)
    }

    func persistActiveTab() {
        guard tabs.loaded else { return }
        persistTask?.cancel()
        persistTask = nil
        persistGeneration += 1
        let generation = persistGeneration
        let showDraft = hasComposerDraft
        if showDraft { draftStatus = .saving }
        tabs.updateActive(
            composer: composer.snapshot, selection: currentSelection(), label: requestTabLabel(composer.messages),
            response: response.snapshot())
        Task {
            do {
                try await tabs.persist()
                guard generation == persistGeneration else { return }
                draftStatus = showDraft ? .saved : .idle
            } catch {
                guard generation == persistGeneration else { return }
                draftStatus = .failed
            }
        }
    }

    func schedulePersist() {
        guard tabs.loaded else { return }
        persistTask?.cancel()
        if hasComposerDraft { draftStatus = .saving }
        persistTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            persistActiveTab()
        }
    }

    func currentSelection() -> RequestSelection {
        RequestSelection(
            providerId: providers.selectedProviderId, modelId: providers.selectedModelId,
            environmentId: environments.selectedEnvironmentId)
    }

    func restoreSelection(_ selection: RequestSelection) {
        Task {
            // Match the web tab restore: a deleted or cleared provider, model, or
            // environment stays empty instead of falling back to the first model.
            try? await providers.applyRequestSelection(
                providerId: selection.providerId, modelId: selection.modelId)
            environments.restoreEnvironment(selection.environmentId)
        }
    }
}
