import SwiftUI

/// The 44px header shared by every panel in the main column.
struct PanelHeader<Content: View>: View {
    var spacing: CGFloat = 8
    var border = Palette.border.opacity(0.7)
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: spacing) { content }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The border is part of the 44px, so content centers in the 43px above it.
            .frame(height: Metrics.panelHeaderHeight - 1)
            .hairlineBelow(border)
    }
}

struct Hairline: View {
    var axis = Axis.horizontal
    var color = Palette.border

    var body: some View {
        Rectangle().fill(color)
            .frame(width: axis == .vertical ? 1 : nil, height: axis == .horizontal ? 1 : nil)
    }
}

extension View {
    /// Adds a 1px rule under the view, taking its own height like a CSS bottom border.
    func hairlineBelow(_ color: Color = Palette.border) -> some View {
        VStack(spacing: 0) {
            self
            Hairline(color: color)
        }
    }

    func hairlineAbove(_ color: Color = Palette.border) -> some View {
        VStack(spacing: 0) {
            Hairline(color: color)
            self
        }
    }
}

/// Icon, title, description, and actions for empty panels and lists.
struct EmptyState<Actions: View>: View {
    var icon: Icon?
    var title: String
    var description: String?
    var isCompact = false
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 12) {
            if let icon { IconView(icon, size: 24).foregroundStyle(Palette.mutedForeground.opacity(0.6)) }
            VStack(spacing: 4) {
                Text(title).textStyle(.body.medium, Palette.foreground.opacity(0.9))
                if let description { Text(description).textStyle(.small, Palette.mutedForeground) }
            }
            if Actions.self != EmptyView.self { HStack(spacing: 8) { actions } }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, isCompact ? 12 : 24)
        .padding(.vertical, isCompact ? 32 : 0)
        .frame(maxWidth: .infinity, maxHeight: isCompact ? nil : .infinity)
        .accessibilityElement(children: .contain)
    }
}

extension EmptyState where Actions == EmptyView {
    init(icon: Icon? = nil, title: String, description: String? = nil, isCompact: Bool = false) {
        self.init(icon: icon, title: title, description: description, isCompact: isCompact) { EmptyView() }
    }
}

/// Form field with a label, an optional hint, and an optional error.
struct Field<Content: View>: View {
    var label: String
    var isRequired = false
    var labelColor = Palette.foreground
    var hint: String?
    var error: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(label)
                if isRequired { Text("*").foregroundStyle(Palette.destructive) }
            }
            .textStyle(.small.medium.solid, labelColor)
            content
            if let error {
                Text(error).textStyle(.small, Palette.destructive)
            } else if let hint {
                Text(hint).textStyle(.small, Palette.mutedForeground)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Badge: View {
    enum Variant { case secondary, outline, ghost }

    var title: String
    var variant = Variant.secondary
    var textStyle = TextStyle.small.medium

    var body: some View {
        Text(title)
            .textStyle(textStyle, Palette.foreground)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(height: 20)
            .surface(
                variant == .secondary ? Palette.secondary : .clear,
                border: variant == .outline ? Palette.border : .clear, radius: 10)
    }
}

/// A row of keyboard keys drawn in the current text color.
struct ShortcutKeys: View {
    var keys: [String]
    var separator: String?

    init(_ shortcut: String, separator: String? = nil) {
        let modifiers: Set<Character> = ["⌘", "⌥", "⌃", "⇧"]
        keys = shortcut.contains(where: modifiers.contains) ? shortcut.map(String.init) : [shortcut]
        self.separator = separator
    }

    init(keys: [String], separator: String? = nil) {
        self.keys = keys
        self.separator = separator
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(keys.indices, id: \.self) { index in
                if index > 0, let separator { Text(separator).textStyle(.small) }
                key(keys[index])
            }
        }
        .accessibilityHidden(true)
    }

    private static let style = TextStyle(size: 10, lineHeight: 10, weight: .medium, tracking: 0.25)

    private func key(_ title: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        return Text(title)
            .font(Self.style.font)
            .tracking(Self.style.tracking)
            .padding(.horizontal, 5)
            .frame(minWidth: 20)
            .frame(height: 20)
            .background { shape.fill(.foreground.opacity(0.1)) }
            .overlay { shape.strokeBorder(.foreground.opacity(0.25)) }
            .fixedSize()
    }
}
