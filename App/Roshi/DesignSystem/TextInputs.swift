import AppKit
import RoshiKit
import SwiftUI

/// The web `Input` component: a 32px field with a 3px focus ring.
struct TextInput: View {
    var placeholder: String
    @Binding var text: String
    var style = TextStyle.regular
    var height: CGFloat = 32
    var fill = Palette.controlFill
    var border = Palette.input
    var leadingInset: CGFloat = 10
    var trailingInset: CGFloat = 10
    var isSecure = false
    var autoFocus = false
    /// Changing this value moves focus to the field and selects its text.
    var focusRequest = 0
    var accessibilityLabel: String?
    var onSubmit: () -> Void = {}
    @FocusState private var isFocused: Bool
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    var body: some View {
        field
            .textFieldStyle(.plain)
            .font(style.font)
            .foregroundStyle(Palette.foreground)
            .focused($isFocused)
            .focusEffectDisabled()
            .onSubmit(onSubmit)
            .padding(.leading, leadingInset + 1)
            .padding(.trailing, trailingInset + 1)
            // Lifts the text half a point, onto the web baseline.
            .padding(.bottom, 1)
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .surface(isEnabled ? fill : Palette.controlFillDisabled, border: isFocused ? Palette.ring : border)
            .focusRing(isFocused)
            .contentShape(Rectangle())
            .onTapGesture { isFocused = true }
            .opacity(isEnabled ? 1 : 0.5)
            .accessibilityLabel(accessibilityLabel ?? placeholder)
            .task {
                guard autoFocus else { return }
                focusAndSelect()
            }
            .onChange(of: focusRequest) { _, _ in focusAndSelect() }
    }

    @ViewBuilder
    private var field: some View {
        let prompt = Text(placeholder).foregroundStyle(Palette.mutedForeground)
        if !isEnabled {
            DisabledFieldText(text: text.isEmpty ? placeholder : text)
        } else if isSecure {
            SecureField("", text: $text, prompt: prompt)
        } else {
            TextField("", text: $text, prompt: prompt)
        }
    }

    private func focusAndSelect() {
        isFocused = true
        DispatchQueue.main.async {
            (NSApp.keyWindow?.firstResponder as? NSTextView)?.selectAll(nil)
        }
    }
}

/// Stands in for a disabled text field, because SwiftUI dims those on top of the web's 50% opacity.
private struct DisabledFieldText: View {
    var text: String

    var body: some View {
        Text(text).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A 28px search box with the magnifier and clear button used in the sidebar lists.
struct SidebarSearchField: View {
    var placeholder: String
    @Binding var text: String
    var focusRequest = 0
    var accessibilityLabel: String

    var body: some View {
        TextInput(
            placeholder: placeholder, text: $text, height: 28,
            fill: Palette.sidebarSearchFill, border: Palette.sidebarBorder, leadingInset: 28,
            trailingInset: 28, focusRequest: focusRequest, accessibilityLabel: accessibilityLabel
        )
        .searchAdornments(text: $text, leading: 8)
    }
}

extension View {
    /// Adds the leading magnifier and, once there is text, the clear button.
    func searchAdornments(text: Binding<String>, leading: CGFloat, iconSize: CGFloat = 12) -> some View {
        overlay(alignment: .leading) {
            IconView(.search, size: iconSize)
                .foregroundStyle(Palette.mutedForeground)
                .padding(.leading, leading)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .trailing) {
            if !text.wrappedValue.isEmpty {
                PlainIconButton(icon: .close, iconSize: 12, label: L10n.string("common.clearSearch")) {
                    text.wrappedValue = ""
                }
                .padding(.trailing, 2)
            }
        }
    }

    func focusRing(_ isFocused: Bool, radius: CGFloat = Radius.large) -> some View {
        overlay {
            RoundedRectangle(cornerRadius: radius + 3)
                .strokeBorder(isFocused ? Palette.ring.opacity(0.5) : .clear, lineWidth: 3)
                .padding(-3)
                .allowsHitTesting(false)
        }
    }
}

/// An icon button without a hover fill, named through the system help tag.
struct PlainIconButton: View {
    var icon: Icon
    var size: CGFloat = 28
    var iconSize = Metrics.iconSize
    var hoverTint = Palette.foreground
    var label: String
    var action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            IconView(icon, size: iconSize)
                .foregroundStyle(isHovered ? hoverTint : Palette.mutedForeground)
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A password field with a reveal button.
struct PasswordInput: View {
    var placeholder: String
    @Binding var text: String
    var autoFocus = false
    var accessibilityLabel: String?
    @State private var isVisible = false

    var body: some View {
        TextInput(
            placeholder: placeholder, text: $text, trailingInset: 32, isSecure: !isVisible, autoFocus: autoFocus,
            accessibilityLabel: accessibilityLabel
        )
        .overlay(alignment: .trailing) {
            IconButton(
                icon: isVisible ? .eyeOff : .eye,
                tooltip: L10n.string(isVisible ? "common.hidePassword" : "common.showPassword")
            ) { isVisible.toggle() }
            .padding(.trailing, 4)
        }
    }
}

/// A compact numeric field with stepper arrows. Keeps partial input until it parses.
struct NumberInput: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var decimals = 0
    var accessibilityLabel: String
    @State private var draft = ""
    @FocusState private var isFocused: Bool
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if isEnabled { TextField("", text: $draft) } else { DisabledFieldText(text: formatted) }
            }
            .textFieldStyle(.plain)
            .font(TextStyle.regular.mono.font)
            .foregroundStyle(Palette.foreground)
            .focused($isFocused)
            .focusEffectDisabled()
            .onSubmit(commit)
            .accessibilityLabel(accessibilityLabel)
            // Lifts the text half a point, onto the web baseline.
            .padding(.bottom, 1)
            VStack(spacing: 0) {
                stepButton(.chevronUp, step)
                stepButton(.chevronDown, -step)
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, 12)
        .frame(width: 80, height: 24)
        .surface(
            isEnabled ? Palette.controlFill : Palette.controlFillDisabled,
            border: isFocused ? Palette.ring : Palette.input
        )
        .focusRing(isFocused)
        .opacity(isEnabled ? 1 : 0.5)
        .onAppear { draft = formatted }
        .onChange(of: value) { _, _ in if !isFocused { draft = formatted } }
        .onChange(of: isFocused) { _, focused in if !focused { commit() } }
        .onChange(of: draft) { _, text in
            guard isFocused, let parsed = Double(text), range.contains(parsed), parsed != value else { return }
            value = parsed
        }
    }

    private var formatted: String { String(format: "%.\(decimals)f", value) }

    private func commit() {
        if let parsed = Double(draft) { value = min(max(parsed, range.lowerBound), range.upperBound) }
        draft = formatted
    }

    private func stepButton(_ icon: Icon, _ delta: Double) -> some View {
        Button {
            value = min(max(value + delta, range.lowerBound), range.upperBound)
            draft = formatted
        } label: {
            IconView(icon, size: 13)
                .foregroundStyle(Palette.mutedForeground)
                .frame(width: 12, height: 9)
                .contentShape(Rectangle())
        }
        .buttonStyle(BareButtonStyle())
        .accessibilityHidden(true)
    }
}
