import AppKit
import RoshiKit
import SwiftUI

/// Request tabs, shown once there are at least two.
struct TabBar: View {
    @Bindable var model: AppModel
    @FocusState private var focusedTab: String?
    @State private var keyboard = TabKeyboardScope()

    var body: some View {
        HStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) { ForEach(model.tabs.tabs) { tab($0) } }
                }
                .scrollIndicators(.never)
                .onChange(of: model.tabs.activeTabId) { _, id in proxy.scrollTo(id) }
            }
            NewTabButton(action: model.addTab)
        }
        .frame(height: 31)
        .background(Palette.background)
        .hairlineBelow(Palette.border.opacity(0.7))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.string("navigation.requestTabs"))
        .background(TabKeyMonitor(scope: keyboard, onKey: handleKey))
        .onChange(of: focusedTab) { _, id in if id != nil { keyboard.isActive = true } }
    }

    private func tab(_ tab: RequestTab) -> some View {
        let isActive = tab.id == model.tabs.activeTabId
        return TabItem(
            label: requestTabLabel(isActive ? model.composer.messages : tab.composer.messages), isActive: isActive,
            onSelect: { select(tab.id) }, onClose: { model.requestCloseTab(tab.id) }
        )
        .focused($focusedTab, equals: tab.id)
        .id(tab.id)
    }

    /// Selecting from the tab bar keeps keyboard focus here instead of moving it to the composer.
    private func select(_ id: String) {
        keyboard.isActive = true
        model.preserveTabKeyboardFocus = true
        if id != model.tabs.activeTabId { model.selectTab(id) }
        guard model.tabs.activeTabId == id else {
            model.preserveTabKeyboardFocus = false
            return
        }
        focusedTab = id
        DispatchQueue.main.async {
            focusedTab = id
            model.preserveTabKeyboardFocus = false
        }
    }

    private func handleKey(_ key: RequestTabListKey) -> Bool {
        guard keyboard.isActive, !model.modalPresented, !isEditingText else { return false }
        if let current = model.tabs.tabs.firstIndex(where: { $0.id == model.tabs.activeTabId }),
            let next = nextRequestTabIndex(current: current, count: model.tabs.tabs.count, key: key)
        {
            select(model.tabs.tabs[next].id)
        }
        return true
    }

    private var isEditingText: Bool {
        let responder = NSApp.keyWindow?.firstResponder
        return responder is NSTextView || responder is NSTextField
    }
}

private struct TabItem: View {
    var label: String
    var isActive: Bool
    var onSelect: () -> Void
    var onClose: () -> Void
    @State private var isHovered = false
    @State private var isCloseHovered = false

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onSelect) {
                Text(label)
                    .textStyle(.small, isActive || isHovered ? Palette.foreground : Palette.mutedForeground)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(isActive)
            .focusEffectDisabled()
            .accessibilityAddTraits(isActive ? .isSelected : [])
            Spacer(minLength: 0)
            closeButton
        }
        .padding(.trailing, 1)
        .frame(maxWidth: 160)
        .frame(height: 28)
        .fixedSize(horizontal: true, vertical: false)
        .background(isActive ? Palette.background : isHovered ? Palette.sidebarAccent : Palette.sidebar)
        .overlay(alignment: .trailing) { Hairline(axis: .vertical, color: Palette.border.opacity(0.5)) }
        .onHover { isHovered = $0 }
        .help(label)
    }

    private var closeButton: some View {
        let title = L10n.string("navigation.closeTabNamed", ["label": label])
        return Button(action: onClose) {
            IconView(.close, size: 10)
                .foregroundStyle(isCloseHovered ? Palette.foreground : Palette.mutedForeground)
                .opacity(isCloseHovered ? 1 : isActive || isHovered ? 0.6 : 0)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isCloseHovered = $0 }
        .padding(.trailing, 2)
        .help(title)
        .accessibilityLabel(title)
    }
}

private struct NewTabButton: View {
    var action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            IconView(.plus)
                .foregroundStyle(isHovered ? Palette.foreground : Palette.mutedForeground)
                .padding(.horizontal, 10)
                .frame(maxHeight: .infinity)
                .background(isHovered ? Palette.sidebarAccent : .clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(L10n.string("navigation.newTab"))
        .accessibilityLabel(L10n.string("navigation.newTab"))
    }
}

// MARK: - Keyboard

/// Whether arrow, Home, and End keys belong to the tab bar.
private final class TabKeyboardScope {
    var isActive = false
}

/// SwiftUI buttons do not receive arrow, Home, and End keys on macOS, so the tab bar listens locally.
/// The keys stay with it only after a tab is focused or clicked, matching the web tab list.
private struct TabKeyMonitor: NSViewRepresentable {
    var scope: TabKeyboardScope
    var onKey: (RequestTabListKey) -> Bool

    func makeCoordinator() -> Coordinator { Coordinator(scope: scope) }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.install()
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { context.coordinator.onKey = onKey }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.remove() }

    @MainActor
    final class Coordinator {
        let scope: TabKeyboardScope
        var onKey: (RequestTabListKey) -> Bool = { _ in false }
        weak var view: NSView?
        private var monitors: [Any] = []

        init(scope: TabKeyboardScope) { self.scope = scope }

        func install() {
            let mouse = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
                let window = event.windowNumber
                let location = event.locationInWindow
                MainActor.assumeIsolated { self?.noteMouseDown(window: window, location: location) }
                return event
            }
            let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard event.modifierFlags.isDisjoint(with: [.command, .option, .control]),
                    let key = Self.key(for: event.keyCode)
                else { return event }
                let handled = MainActor.assumeIsolated { self?.onKey(key) ?? false }
                return handled ? nil : event
            }
            monitors = [mouse, keys].compactMap { $0 }
        }

        func remove() {
            monitors.forEach(NSEvent.removeMonitor)
            monitors = []
        }

        private func noteMouseDown(window: Int, location: NSPoint) {
            guard let view else { return }
            scope.isActive =
                view.window?.windowNumber == window && view.bounds.contains(view.convert(location, from: nil))
        }

        nonisolated private static func key(for code: UInt16) -> RequestTabListKey? {
            switch code {
            case 123: .left
            case 124: .right
            case 115: .home
            case 119: .end
            default: nil
            }
        }
    }
}
