import AppKit
import SwiftUI

/// The web `Textarea`: grows with its content and can be made taller from the corner grip.
struct TextArea: View {
    var placeholder: String
    @Binding var text: String
    var style = TextStyle.regular.mono
    var minHeight: CGFloat
    var border = Palette.input
    var accessibilityLabel: String
    /// A new nonzero value moves focus to the editor.
    var focusRequest = 0
    @State private var isFocused = false
    @State private var resizedHeight: CGFloat?
    @State private var dragStart: CGFloat?
    @State private var height: CGFloat = 0
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    var body: some View {
        GrowingTextView(
            text: $text, isFocused: $isFocused, placeholder: placeholder, style: style, isEnabled: isEnabled,
            focusRequest: focusRequest, accessibilityLabel: accessibilityLabel
        )
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: max(resizedHeight ?? 0, minHeight), alignment: .topLeading)
        .surface(
            isEnabled ? Palette.controlFill : Palette.controlFillDisabled, border: isFocused ? Palette.ring : border
        )
        .focusRing(isFocused)
        .overlay(alignment: .bottomTrailing) { grip }
        .background {
            GeometryReader { geometry in
                Color.clear.onChange(of: geometry.size.height, initial: true) { _, value in height = value }
            }
        }
        .opacity(isEnabled ? 1 : 0.5)
    }

    private var grip: some View {
        Path { path in
            path.move(to: CGPoint(x: 10, y: 2))
            path.addLine(to: CGPoint(x: 2, y: 10))
            path.move(to: CGPoint(x: 10.2, y: 6.2))
            path.addLine(to: CGPoint(x: 6.2, y: 10.2))
        }
        .stroke(.black.opacity(0.5), lineWidth: 1.3)
        .frame(width: 12, height: 12)
        .padding(4)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .global)
                .onChanged { gesture in
                    let start = dragStart ?? height
                    dragStart = start
                    resizedHeight = max(minHeight, start + gesture.translation.height)
                }
                .onEnded { _ in dragStart = nil }
        )
        .resizeCursor(.resizeUpDown)
        .accessibilityHidden(true)
    }
}

private struct GrowingTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    var placeholder: String
    var style: TextStyle
    var isEnabled: Bool
    var focusRequest: Int
    var accessibilityLabel: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PlaceholderTextView {
        let view = PlaceholderTextView(usingTextLayoutManager: false)
        view.delegate = context.coordinator
        view.isRichText = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.focusRingType = .none
        context.coordinator.focusRequest = focusRequest
        return view
    }

    func updateNSView(_ view: PlaceholderTextView, context: Context) {
        context.coordinator.parent = self
        let attributes = Self.attributes(style)
        view.typingAttributes = attributes
        view.insertionPointColor = NSColor(Palette.foreground)
        if view.string != text {
            view.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: attributes))
        }
        view.isEditable = isEnabled
        view.isSelectable = isEnabled
        view.placeholder = placeholder
        view.placeholderAttributes = attributes.merging(
            [.foregroundColor: NSColor(Palette.mutedForeground)]) { _, new in new }
        view.onFocusChange = { focused in
            DispatchQueue.main.async { isFocused = focused }
        }
        view.setAccessibilityLabel(accessibilityLabel)
        if context.coordinator.focusRequest != focusRequest {
            context.coordinator.focusRequest = focusRequest
            if focusRequest != 0 { DispatchQueue.main.async { view.window?.makeFirstResponder(view) } }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PlaceholderTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let storage = NSTextStorage(string: text, attributes: Self.attributes(style))
        let container = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        let layout = NSLayoutManager()
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        let height = layout.usedRect(for: container).height
        let lines = max((height / style.lineHeight).rounded(), 1)
        return CGSize(width: width, height: lines * style.lineHeight)
    }

    private static func attributes(_ style: TextStyle) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = style.lineHeight
        paragraph.maximumLineHeight = style.lineHeight
        paragraph.lineBreakMode = .byWordWrapping
        return [
            .font: style.nsFont, .foregroundColor: NSColor(Palette.foreground), .paragraphStyle: paragraph,
            .baselineOffset: max(style.lineInsets.bottom, 0).rounded(.up),
        ]
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: GrowingTextView?
        var focusRequest = 0

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent?.text = view.string
            view.needsDisplay = true
        }
    }
}

final class PlaceholderTextView: NSTextView {
    var placeholder = "" { didSet { needsDisplay = true } }
    var placeholderAttributes: [NSAttributedString.Key: Any] = [:]
    var onFocusChange: (Bool) -> Void = { _ in }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty else { return }
        placeholder.draw(in: bounds, withAttributes: placeholderAttributes)
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocusChange(true) }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted { onFocusChange(false) }
        return accepted
    }

    /// Tab moves between controls, as it does in the web composer.
    override func insertTab(_ sender: Any?) { window?.selectNextKeyView(self) }
    override func insertBacktab(_ sender: Any?) { window?.selectPreviousKeyView(self) }
}
