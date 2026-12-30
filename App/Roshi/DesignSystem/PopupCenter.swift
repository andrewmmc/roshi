import SwiftUI

enum TooltipEdge { case top, bottom, trailing }

/// Owns the one open menu and tooltip in a window. `PopupLayer` draws them above dialogs.
@MainActor @Observable
final class PopupCenter {
    struct MenuSession {
        var id: UUID
        var anchor: CGRect
        var menu: PopupMenu
    }

    struct TooltipSession {
        var id: UUID
        var anchor: CGRect
        var text: String
        var shortcut: String?
        var edge: TooltipEdge
        var maxWidth: CGFloat
    }

    private(set) var menu: MenuSession?
    private(set) var tooltip: TooltipSession?

    func toggle(_ session: MenuSession) {
        tooltip = nil
        menu = menu?.id == session.id ? nil : session
    }

    func moveAnchor(_ anchor: CGRect, id: UUID) {
        guard menu?.id == id, menu?.anchor != anchor else { return }
        menu?.anchor = anchor
    }

    func closeMenu(id: UUID? = nil) {
        guard id == nil || menu?.id == id else { return }
        menu = nil
    }

    func show(_ session: TooltipSession) {
        guard menu == nil else { return }
        tooltip = session
    }

    func hideTooltip(id: UUID) {
        guard tooltip?.id == id else { return }
        tooltip = nil
    }
}

struct PopupLayer: View {
    var popups: PopupCenter

    var body: some View {
        GeometryReader { geometry in
            let origin = geometry.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                if let session = popups.menu {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { popups.closeMenu() }
                    MenuOverlay(
                        menu: session.menu, anchor: session.anchor.offsetBy(dx: -origin.x, dy: -origin.y),
                        viewport: geometry.size, onClose: { popups.closeMenu() }
                    )
                    .id(session.id)
                }
                if let session = popups.tooltip {
                    TooltipOverlay(
                        session: session, anchor: session.anchor.offsetBy(dx: -origin.x, dy: -origin.y),
                        viewport: geometry.size)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        .allowsHitTesting(popups.menu != nil)
    }
}

// MARK: - Tooltips

private struct TooltipOverlay: View {
    var session: PopupCenter.TooltipSession
    var anchor: CGRect
    var viewport: CGSize
    @State private var size = CGSize.zero

    var body: some View {
        HStack(spacing: 6) {
            Text(session.text).textStyle(.small, Palette.foreground)
            if let shortcut = session.shortcut { ShortcutKeys(shortcut) }
        }
        .foregroundStyle(Palette.foreground)
        .padding(.leading, 13)
        .padding(.trailing, session.shortcut == nil ? 13 : 9)
        .padding(.vertical, 7)
        .surface(Palette.background, border: Palette.border, radius: Radius.medium)
        .frame(maxWidth: session.maxWidth, alignment: .leading)
        .fixedSize(horizontal: size.width < session.maxWidth, vertical: true)
        .background {
            GeometryReader { geometry in
                Color.clear.onChange(of: geometry.size, initial: true) { _, value in size = value }
            }
        }
        .offset(x: position.x, y: position.y)
        .opacity(size == .zero ? 0 : 1)
        .accessibilityHidden(true)
        .transition(.opacity)
    }

    private var position: CGPoint {
        var point = CGPoint(x: anchor.midX - size.width / 2, y: anchor.minY - size.height - 4)
        switch session.edge {
        case .top: if point.y < 5 { point.y = anchor.maxY + 4 }
        case .bottom: point.y = anchor.maxY + 4
        case .trailing: point = CGPoint(x: anchor.maxX + 4, y: anchor.midY - size.height / 2)
        }
        point.x = min(max(point.x, 5), max(viewport.width - size.width - 5, 5))
        point.y = min(max(point.y, 5), max(viewport.height - size.height - 5, 5))
        return point
    }
}

private struct TooltipModifier: ViewModifier {
    var text: String
    var shortcut: String?
    var edge: TooltipEdge
    var delay: Duration
    var maxWidth: CGFloat
    @SwiftUI.Environment(PopupCenter.self) private var popups
    @State private var id = UUID()
    @State private var isHovered = false
    @State private var anchor = CGRect.zero

    func body(content: Content) -> some View {
        content
            .readingFrame { anchor = $0 }
            .onHover { hovering in
                isHovered = hovering
                if !hovering { popups.hideTooltip(id: id) }
            }
            .task(id: isHovered) {
                guard isHovered, !text.isEmpty else { return }
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                popups.show(
                    .init(id: id, anchor: anchor, text: text, shortcut: shortcut, edge: edge, maxWidth: maxWidth))
            }
            .onDisappear { popups.hideTooltip(id: id) }
            .simultaneousGesture(TapGesture().onEnded { popups.hideTooltip(id: id) })
    }
}

extension View {
    func tooltip(
        _ text: String, shortcut: String? = nil, edge: TooltipEdge = .top, delay: Duration = .milliseconds(700),
        maxWidth: CGFloat = 320
    ) -> some View {
        modifier(TooltipModifier(text: text, shortcut: shortcut, edge: edge, delay: delay, maxWidth: maxWidth))
    }

    /// Reports the view's frame in window coordinates.
    func readingFrame(_ onChange: @escaping (CGRect) -> Void) -> some View {
        background {
            GeometryReader { geometry in
                Color.clear.onChange(of: geometry.frame(in: .global), initial: true) { _, frame in onChange(frame) }
            }
        }
    }
}
