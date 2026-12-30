import RoshiKit
import SwiftUI

struct TabOption<Value: Hashable>: Identifiable {
    enum Badge {
        case none, dot
        case count(Int)
    }

    var value: Value
    var title: String
    var badge = Badge.none

    var id: Value { value }
}

/// The web line tabs: 25px triggers with an underline that meets the header border.
struct LineTabs<Value: Hashable>: View {
    @Binding var selection: Value
    var options: [TabOption<Value>]
    /// The list's own padding, which the sidebar drops.
    var inset: CGFloat = 3
    var accessibilityLabel = ""

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                LineTab(option: option, isSelected: option.value == selection) { selection = option.value }
            }
        }
        .fixedSize()
        .padding(.horizontal, inset)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }
}

private struct LineTab<Value: Hashable>: View {
    var option: TabOption<Value>
    var isSelected: Bool
    var action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                LineText(option.title, .small.medium)
                    .foregroundStyle(isSelected || isHovered ? Palette.foreground : Palette.mutedForeground)
                badge
            }
            .lineLimit(1)
            .padding(.horizontal, 13)
            .frame(height: 25)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(isSelected ? Palette.foreground : .clear)
                    .frame(height: 2)
                    .padding(.horizontal, 1)
                    .offset(y: 4)
            }
            .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var badge: some View {
        switch option.badge {
        case .none: EmptyView()
        case .dot: Circle().fill(Palette.primary).frame(width: 6, height: 6).padding(.leading, 4)
        case .count(let count):
            Text(String(count))
                .textStyle(.caption.lineHeight(16).medium, Palette.primaryForeground)
                .padding(.horizontal, 4)
                .frame(minWidth: 16)
                .frame(height: 16)
                .background(Palette.primary, in: Capsule())
                .padding(.leading, 4)
        }
    }
}

/// The Request / Eval switch in the toolbar.
struct ViewToggle: View {
    @Binding var selection: MainView

    var body: some View {
        HStack(spacing: 0) {
            segment(.request, "navigation.request", help: "navigation.requestViewDescription")
            segment(.eval, "navigation.eval", help: "navigation.evalViewDescription")
        }
        .padding(3)
        .frame(height: 32)
        .surface(Palette.muted.opacity(0.3), border: Palette.border.opacity(0.7))
        .fixedSize()
    }

    private func segment(_ view: MainView, _ titleKey: String, help: String) -> some View {
        ViewToggleSegment(title: L10n.string(titleKey), isSelected: selection == view) { selection = view }
            .tooltip(L10n.string(help), edge: .bottom, delay: .milliseconds(500), maxWidth: 208)
    }
}

private struct ViewToggleSegment: View {
    var title: String
    var isSelected: Bool
    var action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            LineText(title, .body.medium)
                .foregroundStyle(isSelected || isHovered ? Palette.foreground : Palette.mutedForeground)
                .padding(.horizontal, 8)
                .frame(minWidth: 44)
                .frame(height: 24)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: Radius.medium).fill(Palette.background)
                            .smallShadow()
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
