import RoshiKit
import SwiftUI

/// A list row whose "…" menu appears on hover. The same menu opens on right click.
struct SidebarRow<Content: View>: View {
    var isActive = false
    var menuLabel: String
    var minMenuWidth: CGFloat = 128
    var action: () -> Void
    @MenuBuilder var menu: () -> [MenuEntry]
    @ViewBuilder var content: Content
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) {
            IconMenu(
                label: menuLabel, openFill: Palette.sidebarAccent, hoverFill: Palette.sidebarAccent,
                minWidth: minMenuWidth, isRevealed: isHovered, entries: menu
            )
            .padding(.trailing, 4)
        }
        .background(fill, in: RoundedRectangle(cornerRadius: Radius.medium))
        .onHover { isHovered = $0 }
        .contextMenu { NativeMenu(entries: menu()) }
    }

    private var fill: Color {
        if isActive { return Palette.sidebarAccent }
        return isHovered ? Palette.sidebarAccent.opacity(0.7) : .clear
    }
}

/// A collapsible folder with its rows.
struct SidebarFolder<Rows: View>: View {
    var name: String
    var count: Int
    @Binding var isExpanded: Bool
    /// Shown under the header when the folder has no rows.
    var emptyText: String?
    var menuLabel = ""
    @MenuBuilder var menu: () -> [MenuEntry]
    @ViewBuilder var rows: Rows
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            if isExpanded {
                if count == 0, let emptyText {
                    Text(emptyText)
                        .textStyle(.caption, Palette.mutedForeground.opacity(0.7))
                        .padding(.leading, 24)
                        .padding(.bottom, 4)
                } else {
                    rows
                }
            }
        }
    }

    private var header: some View {
        let entries = menu()
        return HStack(spacing: 4) {
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 6) {
                    IconView(.chevronRight, size: 12)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .foregroundStyle(Palette.mutedForeground)
                    Text(name)
                        .textCase(.uppercase)
                        .textStyle(.label, Palette.mutedForeground)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(String(count)).textStyle(.caption, Palette.mutedForeground.opacity(0.6))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "1" : "0")
            if !entries.isEmpty {
                IconMenu(
                    label: menuLabel, openFill: Palette.sidebarAccent, hoverFill: Palette.sidebarAccent,
                    isRevealed: isHovered
                ) { entries }
            }
        }
        .padding(4)
        .background(
            isHovered ? Palette.sidebarAccent.opacity(0.5) : .clear, in: RoundedRectangle(cornerRadius: Radius.medium)
        )
        .onHover { isHovered = $0 }
        .contextMenu { NativeMenu(entries: entries) }
    }
}

/// The search field strip under a list header.
struct SidebarSearchBar<Trailing: View>: View {
    var placeholder: String
    @Binding var text: String
    var focusRequest = 0
    var accessibilityLabel: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 4) {
            SidebarSearchField(
                placeholder: placeholder, text: $text, focusRequest: focusRequest,
                accessibilityLabel: accessibilityLabel)
            trailing
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }
}

extension SidebarSearchBar where Trailing == EmptyView {
    init(placeholder: String, text: Binding<String>, accessibilityLabel: String) {
        self.init(placeholder: placeholder, text: text, accessibilityLabel: accessibilityLabel) { EmptyView() }
    }
}
