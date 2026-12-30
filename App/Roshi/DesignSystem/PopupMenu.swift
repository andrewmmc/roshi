import AppKit
import RoshiKit
import SwiftUI

struct MenuItem {
    var title: String
    var icon: Icon?
    var isSelected = false
    var isDestructive = false
    var isDisabled = false
    var children: [MenuEntry] = []
    var action: () -> Void = {}

    init(
        _ title: String, icon: Icon? = nil, isSelected: Bool = false, isDestructive: Bool = false,
        isDisabled: Bool = false, action: @escaping () -> Void = {}
    ) {
        self.title = title
        self.icon = icon
        self.isSelected = isSelected
        self.isDestructive = isDestructive
        self.isDisabled = isDisabled
        self.action = action
    }

    init(_ title: String, icon: Icon? = nil, @MenuBuilder children: () -> [MenuEntry]) {
        self.title = title
        self.icon = icon
        self.children = children()
        isDisabled = self.children.isEmpty
    }
}

enum MenuEntry {
    case item(MenuItem)
    case separator
    case note(String)

    var item: MenuItem? {
        guard case .item(let item) = self else { return nil }
        return item
    }
}

struct MenuSeparator {}

@resultBuilder
enum MenuBuilder {
    static func buildExpression(_ item: MenuItem) -> [MenuEntry] { [.item(item)] }
    static func buildExpression(_ separator: MenuSeparator) -> [MenuEntry] { [.separator] }
    static func buildExpression(_ entry: MenuEntry) -> [MenuEntry] { [entry] }
    static func buildExpression(_ entries: [MenuEntry]) -> [MenuEntry] { entries }
    static func buildBlock(_ parts: [MenuEntry]...) -> [MenuEntry] { parts.flatMap { $0 } }
    static func buildOptional(_ part: [MenuEntry]?) -> [MenuEntry] { part ?? [] }
    static func buildEither(first part: [MenuEntry]) -> [MenuEntry] { part }
    static func buildEither(second part: [MenuEntry]) -> [MenuEntry] { part }
    static func buildArray(_ parts: [[MenuEntry]]) -> [MenuEntry] { parts.flatMap { $0 } }
}

struct PopupMenu {
    enum Kind {
        /// Select popups place the chosen item over the trigger text.
        case select
        /// Dropdown menus open 4px below the trigger.
        case dropdown(HorizontalAlignment)
    }

    var kind: Kind
    var entries: [MenuEntry]
    var minWidth: CGFloat
    /// The send menu uses 12px text inside a dropdown.
    var usesSmallText = false

    var metrics: MenuMetrics {
        switch kind {
        case .select: .init(rowHeight: 24, textStyle: .small, iconSize: 14, itemSpacing: 8, trailingInset: 24)
        case .dropdown:
            .init(
                rowHeight: usesSmallText ? 24 : 28, textStyle: usesSmallText ? .small : .regular, iconSize: 16,
                itemSpacing: 6, trailingInset: 6)
        }
    }
}

struct MenuMetrics {
    static let padding: CGFloat = 4
    static let separatorHeight: CGFloat = 9
    static let noteHeight: CGFloat = 40

    var rowHeight: CGFloat
    var textStyle: TextStyle
    var iconSize: CGFloat
    var itemSpacing: CGFloat
    var trailingInset: CGFloat

    func height(of entry: MenuEntry) -> CGFloat {
        switch entry {
        case .item: rowHeight
        case .separator: Self.separatorHeight
        case .note: Self.noteHeight
        }
    }

    func height(of entries: [MenuEntry]) -> CGFloat {
        entries.reduce(Self.padding * 2) { $0 + height(of: $1) }
    }

    /// Distance from the top of the panel to the row at `index`.
    func offset(of index: Int, in entries: [MenuEntry]) -> CGFloat {
        entries.prefix(index).reduce(Self.padding) { $0 + height(of: $1) }
    }

    /// Width needed to show every title in full.
    func fittingWidth(_ entries: [MenuEntry]) -> CGFloat {
        entries.compactMap(\.item).map { item in
            let text = (item.title as NSString).size(withAttributes: [.font: textStyle.nsFont]).width.rounded(.up)
            let icon = item.icon == nil ? 0 : iconSize + itemSpacing
            let chevron = item.children.isEmpty ? 0 : iconSize + itemSpacing
            return text + icon + chevron + 6 + trailingInset + Self.padding * 2 + 1
        }.max() ?? 0
    }
}

// MARK: - Overlay

struct MenuOverlay: View {
    var menu: PopupMenu
    var anchor: CGRect
    var viewport: CGSize
    var onClose: () -> Void
    @State private var highlighted: Int?
    @State private var openSubmenu: Int?
    @State private var submenuHighlighted: Int?

    var body: some View {
        let frame = menuFrame
        ZStack(alignment: .topLeading) {
            MenuPanel(
                entries: menu.entries, metrics: menu.metrics, height: frame.height, highlighted: $highlighted,
                openSubmenu: openSubmenu, onSelect: select, onHover: hover
            )
            .frame(width: frame.width, height: frame.height)
            .floatingSurface()
            .offset(x: frame.minX, y: frame.minY)
            if let openSubmenu, let item = menu.entries[openSubmenu].item {
                let submenu = submenuFrame(item.children, row: openSubmenu, parent: frame)
                MenuPanel(
                    entries: item.children, metrics: menu.metrics, height: submenu.height,
                    highlighted: $submenuHighlighted, openSubmenu: nil,
                    onSelect: { run(item.children[$0].item) }, onHover: { submenuHighlighted = $0 }
                )
                .frame(width: submenu.width, height: submenu.height)
                .floatingSurface()
                .offset(x: submenu.minX, y: submenu.minY)
            }
        }
        .background(MenuKeyMonitor(onKey: handleKey))
        .onAppear { if case .select = menu.kind { highlighted = selectedIndex } }
        .accessibilityAddTraits(.isModal)
    }

    // MARK: Layout

    private var selectedIndex: Int? { menu.entries.firstIndex { $0.item?.isSelected == true } }

    private var menuFrame: CGRect {
        let metrics = menu.metrics
        let content = metrics.height(of: menu.entries)
        var width = max(anchor.width, menu.minWidth)
        if case .dropdown = menu.kind { width = max(width, metrics.fittingWidth(menu.entries)) }
        width = min(width, viewport.width - 10)

        if case .select = menu.kind, let frame = overlappingFrame(width: width, content: content) { return frame }

        let below = viewport.height - anchor.maxY - 9
        let above = anchor.minY - 9
        let opensBelow = content <= below || below >= above
        let height = min(content, opensBelow ? below : above)
        let x: CGFloat =
            switch menu.kind {
            case .select: anchor.midX - width / 2
            case .dropdown(.trailing): anchor.maxX - width
            case .dropdown: anchor.minX
            }
        return CGRect(
            x: min(max(x, 5), viewport.width - width - 5), y: opensBelow ? anchor.maxY + 4 : anchor.minY - 4 - height,
            width: width, height: height)
    }

    /// Puts the selected row over the trigger, unless the trigger is too close to a window edge.
    private func overlappingFrame(width: CGFloat, content: CGFloat) -> CGRect? {
        guard anchor.minY >= 20, anchor.maxY <= viewport.height - 40 else { return nil }
        let metrics = menu.metrics
        let row = metrics.offset(of: selectedIndex ?? 0, in: menu.entries) + metrics.rowHeight / 2
        let ideal = anchor.midY - row
        let top = max(ideal, 10)
        let bottom = min(ideal + content, viewport.height - 10)
        guard bottom - top >= min(content, 100) else { return nil }
        // The trigger text starts after 11px, and row text after 10px.
        let x = min(max(anchor.minX + 1, 5), viewport.width - width - 5)
        return CGRect(x: x, y: top, width: width, height: bottom - top)
    }

    private func submenuFrame(_ entries: [MenuEntry], row: Int, parent: CGRect) -> CGRect {
        let metrics = menu.metrics
        let width = max(96, metrics.fittingWidth(entries))
        let height = min(metrics.height(of: entries), viewport.height - 10)
        let x =
            parent.maxX - 4 + width <= viewport.width - 5 ? parent.maxX - 4 : parent.minX + 4 - width
        let y = parent.minY + metrics.offset(of: row, in: menu.entries) - 3
        return CGRect(x: x, y: min(y, viewport.height - height - 5), width: width, height: height)
    }

    // MARK: Interaction

    private func hover(_ index: Int?) {
        highlighted = index
        guard let index, let item = menu.entries[index].item else { return }
        openSubmenu = item.children.isEmpty || item.isDisabled ? nil : index
        submenuHighlighted = nil
    }

    private func select(_ index: Int) {
        guard let item = menu.entries[index].item, !item.isDisabled else { return }
        if item.children.isEmpty { run(item) } else { openSubmenu = index }
    }

    private func run(_ item: MenuItem?) {
        guard let item, !item.isDisabled else { return }
        onClose()
        item.action()
    }

    private func handleKey(_ key: MenuKey) {
        let children = openSubmenu.flatMap { menu.entries[$0].item?.children }
        let inSubmenu = children != nil && submenuHighlighted != nil
        switch key {
        case .escape: onClose()
        case .up, .down, .home, .end:
            if inSubmenu, let children {
                submenuHighlighted = next(key, from: submenuHighlighted, in: children)
            } else {
                highlighted = next(key, from: highlighted, in: menu.entries)
                openSubmenu = nil
            }
        case .left:
            openSubmenu = nil
            submenuHighlighted = nil
        case .right:
            guard let highlighted, let item = menu.entries[highlighted].item, !item.children.isEmpty else { return }
            openSubmenu = highlighted
            submenuHighlighted = next(.home, from: nil, in: item.children)
        case .select:
            if inSubmenu, let children, let submenuHighlighted {
                run(children[submenuHighlighted].item)
            } else if let highlighted {
                select(highlighted)
            }
        }
    }

    private func next(_ key: MenuKey, from index: Int?, in entries: [MenuEntry]) -> Int? {
        let enabled = entries.indices.filter { entries[$0].item.map { !$0.isDisabled } ?? false }
        guard let first = enabled.first, let last = enabled.last else { return nil }
        switch key {
        case .home: return first
        case .end: return last
        case .up: return enabled.last { $0 < index ?? 0 } ?? last
        default: return enabled.first { $0 > index ?? -1 } ?? first
        }
    }
}

private struct MenuPanel: View {
    var entries: [MenuEntry]
    var metrics: MenuMetrics
    var height: CGFloat
    @Binding var highlighted: Int?
    var openSubmenu: Int?
    var onSelect: (Int) -> Void
    var onHover: (Int?) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(entries.indices, id: \.self) { index in
                        row(index).id(index)
                    }
                }
                .padding(MenuMetrics.padding)
            }
            .scrollIndicators(.never)
            .scrollDisabled(metrics.height(of: entries) <= height)
            .onAppear {
                guard let index = entries.firstIndex(where: { $0.item?.isSelected == true }) else { return }
                proxy.scrollTo(index)
            }
            .onChange(of: highlighted) { _, index in
                if let index { proxy.scrollTo(index) }
            }
        }
    }

    @ViewBuilder
    private func row(_ index: Int) -> some View {
        switch entries[index] {
        case .item(let item):
            MenuRow(
                item: item, metrics: metrics, isHighlighted: highlighted == index || openSubmenu == index,
                action: { onSelect(index) }
            )
            .onHover { if $0 && !item.isDisabled { onHover(index) } }
        case .separator:
            Rectangle().fill(Palette.border)
                .frame(height: 1)
                .padding(.horizontal, -MenuMetrics.padding)
                .padding(.vertical, 4)
        case .note(let text):
            Text(text)
                .textStyle(.small, Palette.mutedForeground)
                .frame(maxWidth: .infinity)
                .frame(height: MenuMetrics.noteHeight)
        }
    }
}

private struct MenuRow: View {
    var item: MenuItem
    var metrics: MenuMetrics
    var isHighlighted: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: metrics.itemSpacing) {
                if let icon = item.icon { IconView(icon, size: metrics.iconSize) }
                Text(item.title).textStyle(metrics.textStyle).lineLimit(1)
                Spacer(minLength: 0)
                if !item.children.isEmpty { IconView(.chevronRight, size: metrics.iconSize) }
            }
            .foregroundStyle(foreground)
            .padding(.leading, 6)
            .padding(.trailing, metrics.trailingInset)
            .frame(height: metrics.rowHeight)
            .overlay(alignment: .trailing) {
                if item.isSelected {
                    IconView(.check).foregroundStyle(Palette.accentForeground).padding(.trailing, 6)
                }
            }
            .background(fill, in: RoundedRectangle(cornerRadius: Radius.medium))
            .contentShape(Rectangle())
        }
        .buttonStyle(BareButtonStyle())
        .opacity(item.isDisabled ? 0.5 : 1)
        .disabled(item.isDisabled)
        .accessibilityAddTraits(item.isSelected ? .isSelected : [])
    }

    private var foreground: Color {
        if item.isDestructive { return Palette.destructive }
        return isHighlighted ? Palette.accentForeground : Palette.foreground
    }

    private var fill: Color {
        guard isHighlighted else { return .clear }
        return item.isDestructive ? Palette.destructiveFill : Palette.accent
    }
}

// MARK: - Keyboard

private enum MenuKey { case up, down, left, right, home, end, select, escape }

/// Menus are drawn in the window, so they read their keys from a local monitor while open.
private struct MenuKeyMonitor: NSViewRepresentable {
    var onKey: (MenuKey) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        context.coordinator.install()
        return NSView()
    }

    func updateNSView(_ view: NSView, context: Context) { context.coordinator.onKey = onKey }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.remove() }

    @MainActor
    final class Coordinator {
        var onKey: (MenuKey) -> Void = { _ in }
        private var monitor: Any?

        func install() {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let key = Self.key(for: event.keyCode) else { return event }
                MainActor.assumeIsolated { self?.onKey(key) }
                return nil
            }
        }

        func remove() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        nonisolated private static func key(for code: UInt16) -> MenuKey? {
            switch code {
            case 126: .up
            case 125: .down
            case 123: .left
            case 124: .right
            case 115: .home
            case 119: .end
            case 36, 49, 76: .select
            case 53: .escape
            default: nil
            }
        }
    }
}

/// The same entries as a system menu, for right clicks.
struct NativeMenu: View {
    var entries: [MenuEntry]

    var body: some View {
        ForEach(entries.indices, id: \.self) { index in
            switch entries[index] {
            case .item(let item): button(item)
            case .separator: Divider()
            case .note(let text): Text(text)
            }
        }
    }

    @ViewBuilder
    private func button(_ item: MenuItem) -> some View {
        if item.children.isEmpty {
            Button(item.title, role: item.isDestructive ? .destructive : nil, action: item.action)
                .disabled(item.isDisabled)
        } else {
            Menu(item.title) {
                ForEach(item.children.indices, id: \.self) { index in
                    if let child = item.children[index].item { Button(child.title, action: child.action) }
                }
            }
        }
    }
}
