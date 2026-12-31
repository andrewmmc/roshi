import SwiftUI

/// Opens a popup menu from any label.
struct MenuTrigger<Label: View>: View {
    var menu: () -> PopupMenu
    /// Receives whether the menu is open.
    @ViewBuilder var label: (Bool) -> Label
    @SwiftUI.Environment(PopupCenter.self) private var popups
    @State private var id = UUID()
    @State private var anchor = CGRect.zero

    var body: some View {
        Button {
            popups.toggle(.init(id: id, anchor: anchor, menu: menu()))
        } label: {
            label(popups.menu?.id == id)
        }
        .buttonStyle(BareButtonStyle())
        .readingFrame { frame in
            anchor = frame
            popups.moveAnchor(frame, id: id)
        }
        .onDisappear { popups.closeMenu(id: id) }
    }
}

/// The web `Select` trigger.
struct SelectField: View {
    var title: String
    var textStyle = TextStyle.small
    var height: CGFloat = 32
    var radius = Radius.large
    var minMenuWidth: CGFloat = 144
    var isPlaceholder = false
    var accessibilityLabel: String
    @MenuBuilder var entries: () -> [MenuEntry]
    @SwiftUI.Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        MenuTrigger {
            PopupMenu(kind: .select, entries: entries(), minWidth: minMenuWidth)
        } label: { _ in
            HStack(spacing: 6) {
                Text(title)
                    .textStyle(textStyle, isPlaceholder ? Palette.mutedForeground : Palette.foreground)
                    .fixedSize()
                    .frame(
                        minWidth: 0, idealWidth: textStyle.width(of: title), maxWidth: .infinity, alignment: .leading
                    )
                    .clipped()
                IconView(.chevronDown, size: 16).foregroundStyle(Palette.mutedForeground)
            }
            .padding(.leading, 11)
            .padding(.trailing, 9)
            .frame(height: height)
            .surface(
                isHovered ? Palette.controlFillHover : Palette.controlFill, border: Palette.input, radius: radius
            )
            .contentShape(Rectangle())
        }
        .opacity(isEnabled ? 1 : 0.5)
        .onHover { isHovered = $0 && isEnabled }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(title)
    }
}

extension SelectField {
    /// A select over a fixed list of values.
    init<Value: Hashable>(
        selection: Binding<Value>, options: [(value: Value, title: String)], title: String? = nil,
        textStyle: TextStyle = .small, height: CGFloat = 32, radius: CGFloat = Radius.large, accessibilityLabel: String
    ) {
        self.init(
            title: title ?? options.first { $0.value == selection.wrappedValue }?.title ?? "", textStyle: textStyle,
            height: height, radius: radius, accessibilityLabel: accessibilityLabel
        ) {
            for option in options {
                MenuItem(option.title, isSelected: option.value == selection.wrappedValue) {
                    selection.wrappedValue = option.value
                }
            }
        }
    }
}

/// A 28px icon that opens a dropdown menu.
struct IconMenu: View {
    var icon = Icon.ellipsis
    var label: String
    var openFill = Palette.muted
    var hoverFill = Palette.ghostHover
    var minWidth: CGFloat = 128
    var showsTooltip = false
    /// Row menus stay clickable and reachable by VoiceOver while their icon is hidden.
    var isRevealed = true
    @MenuBuilder var entries: () -> [MenuEntry]
    @State private var isHovered = false

    var body: some View {
        MenuTrigger {
            PopupMenu(kind: .dropdown(.trailing), entries: entries(), minWidth: minWidth)
        } label: { isOpen in
            IconView(icon)
                .foregroundStyle(isOpen || isHovered ? Palette.foreground : Palette.mutedForeground)
                .opacity(isRevealed || isOpen || isHovered ? 1 : 0)
                .frame(width: 28, height: 28)
                .background(
                    isOpen ? openFill : isHovered ? hoverFill : .clear,
                    in: RoundedRectangle(cornerRadius: Radius.medium)
                )
                .contentShape(Rectangle())
        }
        .onHover { isHovered = $0 }
        .tooltip(showsTooltip ? label : "")
        .accessibilityLabel(label)
    }
}
