import AppKit
import RoshiKit
import SwiftUI

enum ButtonVariant {
    case primary, outline, ghost, destructive
}

enum ButtonSize {
    case regular, small, extraSmall

    var height: CGFloat {
        switch self {
        case .regular: 32
        case .small: 28
        case .extraSmall: 24
        }
    }

    var padding: CGFloat { self == .extraSmall ? 8 : 10 }
    var radius: CGFloat { self == .regular ? Radius.large : Radius.medium }

    var textStyle: TextStyle {
        switch self {
        case .regular: .regular.medium
        case .small: .button.medium
        case .extraSmall: .small.medium
        }
    }
}

/// Draws only the label. The plain style also dims disabled labels, on top of the web's own 50%.
struct BareButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// The web `Button` component.
struct ActionButtonStyle: ButtonStyle {
    var variant: ButtonVariant = .primary
    var size: ButtonSize = .regular
    /// Stretches the button across its container.
    var fills = false
    /// Replaces the default 10px side padding.
    var padding: CGFloat?
    /// Replaces the size's text style, for quieter footer actions.
    var textStyle: TextStyle?
    var foreground: Color?
    /// Drops the corners on one side, for split buttons.
    var corners = SplitCorners.none
    var isSelected = false

    enum SplitCorners { case none, leading, trailing }

    func makeBody(configuration: Configuration) -> some View {
        ActionButtonBody(style: self, configuration: configuration)
    }
}

private struct ActionButtonBody: View {
    let style: ActionButtonStyle
    let configuration: ButtonStyleConfiguration
    @SwiftUI.Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let textStyle = style.textStyle ?? style.size.textStyle
        configuration.label
            .environment(\.buttonTextStyle, textStyle)
            .textStyle(textStyle)
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, (style.padding ?? style.size.padding) + 1)
            .frame(maxWidth: style.fills ? .infinity : nil)
            .frame(height: style.size.height)
            .background(fill, in: shape)
            .overlay { shape.strokeBorder(border) }
            .background { if style.variant == .primary { shape.fill(.clear).smallShadow(radius: style.size.radius) } }
            .fixedSize(horizontal: !style.fills, vertical: true)
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.5)
            .onHover { isHovered = $0 && isEnabled }
    }

    private var active: Bool { isHovered || configuration.isPressed }

    private var shape: UnevenRoundedRectangle {
        let radius = style.size.radius
        let leading = style.corners == .trailing ? 0 : radius
        let trailing = style.corners == .leading ? 0 : radius
        return UnevenRoundedRectangle(
            topLeadingRadius: leading, bottomLeadingRadius: leading, bottomTrailingRadius: trailing,
            topTrailingRadius: trailing)
    }

    private var foreground: Color {
        if let foreground = style.foreground { return foreground }
        return switch style.variant {
        case .primary: Palette.primaryForeground
        case .outline: style.isSelected ? Palette.accentForeground : Palette.foreground
        case .ghost: Palette.foreground
        case .destructive: Palette.destructive
        }
    }

    private var fill: Color {
        switch style.variant {
        case .primary: Palette.primary.opacity(configuration.isPressed ? 0.9 : 1)
        case .outline:
            style.isSelected ? Palette.accent : active ? Palette.outlineFillHover : Palette.outlineFill
        case .ghost: active ? Palette.ghostHover : .clear
        case .destructive: active ? Palette.destructiveFillHover : Palette.destructiveFill
        }
    }

    private var border: Color {
        switch style.variant {
        case .primary: Palette.primary
        case .outline: Palette.outlineBorder
        case .ghost, .destructive: .clear
        }
    }
}

/// Icon, title, and optional shortcut keys inside a button.
struct ActionLabel: View {
    var title: String
    var icon: Icon?
    var iconSize: CGFloat = Metrics.iconSize
    /// Buttons put a 6px margin after the icon on top of their own 4px gap.
    var spacing: CGFloat = 10
    var shortcut: String?
    @SwiftUI.Environment(\.buttonTextStyle) private var textStyle

    init(
        _ title: String, icon: Icon? = nil, iconSize: CGFloat = Metrics.iconSize, spacing: CGFloat = 10,
        shortcut: String? = nil
    ) {
        self.title = title
        self.icon = icon
        self.iconSize = iconSize
        self.spacing = spacing
        self.shortcut = shortcut
    }

    var body: some View {
        HStack(spacing: spacing) {
            if let icon { IconView(icon, size: iconSize) }
            Text(title).fixedSize().frame(width: textStyle.width(of: title))
            if let shortcut { ShortcutKeys(shortcut) }
        }
    }
}

extension EnvironmentValues {
    /// The style of the enclosing `ActionButtonStyle`, which labels need to measure themselves.
    @Entry fileprivate var buttonTextStyle = TextStyle.button.medium
}

/// Square ghost button holding one icon, with a tooltip that also names it for VoiceOver.
struct IconButton: View {
    var icon: Icon
    var size: CGFloat = 28
    var iconSize: CGFloat = 16
    var tint = Palette.mutedForeground
    var hoverTint = Palette.foreground
    var isActive = false
    var showsDot = false
    var tooltip: String
    var shortcut: String?
    var tooltipEdge = TooltipEdge.top
    /// Names the button for VoiceOver when the tooltip alone is ambiguous.
    var accessibilityLabel: String?
    var action: () -> Void
    @SwiftUI.Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            IconView(icon, size: iconSize)
                .foregroundStyle(isActive ? Palette.primary : isHovered ? hoverTint : tint)
                .frame(width: size, height: size)
                .overlay(alignment: .topTrailing) {
                    if showsDot { Circle().fill(Palette.primary).frame(width: 6, height: 6).padding(7) }
                }
                .background(fill, in: RoundedRectangle(cornerRadius: Radius.medium))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.5)
        .onHover { isHovered = $0 && isEnabled }
        .tooltip(tooltip, shortcut: shortcut, edge: tooltipEdge)
        .accessibilityLabel(accessibilityLabel ?? tooltip)
    }

    private var fill: Color {
        if isActive { return Palette.sidebarAccent }
        return isHovered ? Palette.ghostHover : .clear
    }
}

/// Copies text and shows a check mark for two seconds.
struct CopyButton: View {
    var text: String
    var label = L10n.string("common.copyToClipboard")
    var shortcut: String?
    @SwiftUI.Environment(ToastStore.self) private var toasts
    @State private var copied = false

    var body: some View {
        IconButton(
            icon: copied ? .check : .copy, tint: copied ? Palette.success : Palette.mutedForeground,
            hoverTint: copied ? Palette.success : Palette.foreground,
            tooltip: copied ? L10n.string("common.copied") : label,
            shortcut: copied ? nil : shortcut, accessibilityLabel: label
        ) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            toasts.show(L10n.string("common.copiedToClipboard"))
        }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}
