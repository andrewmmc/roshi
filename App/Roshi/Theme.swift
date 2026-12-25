import AppKit
import RoshiKit
import SwiftUI

/// Colors and controls matching the original Roshi desktop theme:
/// warm off-white surfaces, hairline borders, underline tabs, and a near-black primary action.
enum RoshiTheme {
    static let radius: CGFloat = 6

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(11, 12, 14) : rgb(253, 253, 251)
    }

    static func sidebar(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(15, 17, 19) : rgb(250, 249, 247)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(17, 19, 21) : rgb(254, 254, 253)
    }

    static func foreground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(230, 232, 235) : rgb(14, 13, 11)
    }

    static func mutedForeground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(132, 134, 137) : rgb(100, 99, 96)
    }

    static func border(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.08) : rgb(228, 227, 224)
    }

    static func input(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.12) : rgb(228, 227, 224)
    }

    static func muted(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(28, 30, 33) : rgb(242, 241, 238)
    }

    static func destructive(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(255, 100, 103) : rgb(223, 34, 37)
    }

    /// Original select/input wash: muted at 20% over the canvas.
    static func controlFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.06) : rgb(242, 241, 238).opacity(0.2)
    }

    static func primary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(210, 212, 215) : rgb(28, 26, 24)
    }

    static func primaryForeground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(17, 19, 21) : rgb(251, 250, 249)
    }

    static func sidebarAccent(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(31, 33, 35) : rgb(239, 238, 235)
    }

    static func jsonKey(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(125, 211, 252) : rgb(3, 105, 161)
    }

    static func jsonString(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(110, 231, 183) : rgb(4, 120, 87)
    }

    static func jsonNumber(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(252, 211, 77) : rgb(180, 83, 9)
    }

    static func jsonLiteral(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(196, 181, 253) : rgb(109, 40, 217)
    }

    static func diffInsert(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(134, 239, 172) : rgb(21, 128, 61)
    }

    static func diffDelete(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(252, 165, 165) : rgb(185, 28, 28)
    }

    /// Original warning copy: amber-600 in light mode, amber-400 in dark mode.
    static func warning(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(251, 191, 36) : rgb(217, 119, 6)
    }

    /// Original success marks: green-600 in light mode, green-400 in dark mode.
    static func success(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? rgb(74, 222, 128) : rgb(22, 163, 74)
    }

    static func diffInsertFill(_ scheme: ColorScheme) -> Color {
        rgb(34, 197, 94).opacity(0.15)
    }

    static func diffDeleteFill(_ scheme: ColorScheme) -> Color {
        rgb(239, 68, 68).opacity(0.15)
    }

    /// Original rating stars: yellow-500.
    static let rating = rgb(234, 179, 8)

    static func nsBackground(_ scheme: ColorScheme) -> NSColor {
        scheme == .dark
            ? NSColor(srgbRed: 11 / 255, green: 12 / 255, blue: 14 / 255, alpha: 1)
            : NSColor(srgbRed: 253 / 255, green: 253 / 255, blue: 251 / 255, alpha: 1)
    }

    private static func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
        Color(red: red / 255, green: green / 255, blue: blue / 255)
    }
}

/// Keeps the macOS titlebar on the same warm canvas as the original window, instead of system white or graphite.
/// Hides persistent AppKit scrollbars so lists and text editors match the original overlay scrollbars.
struct RoshiHideScrollers: NSViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.view = view
        context.coordinator.start()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.view = nsView
        context.coordinator.hide()
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator {
        weak var view: NSView?
        private var timer: Timer?

        func start() {
            hide()
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.hide()
                }
            }
        }

        func stop() {
            timer?.invalidate()
            timer = nil
        }

        func hide() {
            hideRoshiNativeScrollers(in: view?.window?.contentView)
            for window in NSApp.windows {
                hideRoshiNativeScrollers(in: window.contentView)
            }
        }
    }
}

struct RoshiWindowChrome: NSViewRepresentable {
    var scheme: ColorScheme

    func makeNSView(context: Context) -> RoshiWindowChromeView {
        let view = RoshiWindowChromeView()
        view.scheme = scheme
        return view
    }

    func updateNSView(_ nsView: RoshiWindowChromeView, context: Context) {
        nsView.scheme = scheme
        nsView.applyChrome()
    }
}

@MainActor
final class RoshiWindowChromeView: NSView {
    var scheme: ColorScheme = .light

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyChrome()
    }

    func applyChrome() {
        applyRoshiWindowChrome(scheme, window: window)
    }
}

@MainActor
func applyRoshiWindowChrome(_ scheme: ColorScheme, window: NSWindow? = nil) {
    let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
    // Drive the app appearance from the stored theme. Reading the window's
    // current appearance back into SwiftUI otherwise traps the window in dark mode.
    NSApp.appearance = appearance
    let windows = window.map { [$0] } ?? NSApp.windows
    for window in windows where window.isVisible || window == NSApp.keyWindow {
        window.titlebarAppearsTransparent = true
        window.backgroundColor = RoshiTheme.nsBackground(scheme)
        window.isOpaque = true
        window.appearance = appearance
        hideRoshiNativeScrollers(in: window.contentView)
        // SwiftUI creates text and list scroll views after the first layout pass.
        DispatchQueue.main.async {
            hideRoshiNativeScrollers(in: window.contentView)
        }
    }
}

@MainActor
func hideRoshiNativeScrollers(in view: NSView?) {
    guard let view else { return }
    if let scroll = view as? NSScrollView {
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.hasVerticalScroller = false
        scroll.hasHorizontalScroller = false
    }
    for subview in view.subviews {
        hideRoshiNativeScrollers(in: subview)
    }
}

struct UnderlineTabs<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]
    var accessibilityLabel: String = ""
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 14) {
            ForEach(options, id: \.0) { value, title in
                let selected = selection == value
                Button {
                    selection = value
                } label: {
                    VStack(spacing: 5) {
                        Text(title)
                            .font(.system(size: 12, weight: selected ? .semibold : .regular))
                            .foregroundStyle(
                                selected
                                    ? RoshiTheme.foreground(colorScheme) : RoshiTheme.mutedForeground(colorScheme)
                            )
                            .lineLimit(1)
                        Rectangle()
                            .fill(selected ? RoshiTheme.foreground(colorScheme) : Color.clear)
                            .frame(height: 1.5)
                    }
                    // Keep the underline as wide as the label. A flexible rectangle
                    // otherwise stretches each tab across the row.
                    .fixedSize(horizontal: true, vertical: false)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(RoshiTheme.border(colorScheme))
                .frame(height: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Window-level menu host so selects and icon menus can draw the original hairline popup
/// without a macOS popover arrow or system chrome.
@MainActor
final class RoshiMenuPresenter: ObservableObject {
    struct Session {
        var id: UUID
        var anchor: CGRect
        var content: AnyView
    }

    @Published var session: Session?

    var isOpen: Bool { session != nil }

    func present(id: UUID, anchor: CGRect, content: AnyView) {
        session = Session(id: id, anchor: anchor, content: content)
    }

    func updateAnchor(_ anchor: CGRect, id: UUID) {
        guard session?.id == id else { return }
        session?.anchor = anchor
    }

    func close(id: UUID? = nil) {
        if let id, session?.id != id { return }
        session = nil
    }
}

struct RoshiMenuHost: View {
    @ObservedObject var menus: RoshiMenuPresenter
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @State private var menuSize = CGSize(width: 160, height: 80)

    var body: some View {
        if let session = menus.session {
            GeometryReader { geo in
                let host = geo.frame(in: .global)
                let width = max(session.anchor.width, 160)
                let localMinX = session.anchor.minX - host.minX
                let localMinY = session.anchor.minY - host.minY
                let localMaxY = session.anchor.maxY - host.minY
                let placeAbove =
                    localMaxY + 4 + menuSize.height > geo.size.height - 8
                    && localMinY > menuSize.height + 8
                let y =
                    placeAbove
                    ? max(8, localMinY - 4 - menuSize.height)
                    : localMaxY + 4
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { menus.close() }
                session.content
                    .frame(minWidth: width, alignment: .leading)
                    .background(RoshiTheme.card(colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(RoshiTheme.foreground(colorScheme).opacity(0.06), lineWidth: 1)
                    }
                    .shadow(color: Color.black.opacity(0.08), radius: 12, y: 4)
                    .fixedSize(horizontal: true, vertical: true)
                    .background(
                        GeometryReader { menuGeo in
                            Color.clear
                                .onAppear { menuSize = menuGeo.size }
                                .onChange(of: menuGeo.size) { _, size in menuSize = size }
                        }
                    )
                    .offset(
                        x: min(max(8, localMinX), max(8, geo.size.width - menuSize.width - 8)),
                        y: y
                    )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// Quiet menu select matching the original hairline dropdown, not a macOS pop-up button.
struct RoshiSelect<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]
    var accessibilityLabel: String = ""

    var body: some View {
        RoshiMenuSelect(
            title: options.first(where: { $0.0 == selection })?.1 ?? options.first?.1 ?? "",
            accessibilityLabel: accessibilityLabel
        ) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                Button(option.1) { selection = option.0 }
            }
        }
    }
}

struct RoshiMenuSelect<Content: View>: View {
    let title: String
    var accessibilityLabel: String = ""
    var expands: Bool = true
    @ViewBuilder var content: () -> Content
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @SwiftUI.Environment(\.isEnabled) private var isEnabled
    @EnvironmentObject private var menus: RoshiMenuPresenter
    @State private var menuID = UUID()
    @State private var anchor = CGRect.zero

    var body: some View {
        Button {
            guard isEnabled else { return }
            toggleMenu()
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if expands {
                    Spacer(minLength: 4)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
            }
            .foregroundStyle(RoshiTheme.foreground(colorScheme))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .frame(maxWidth: expands ? .infinity : nil, alignment: .leading)
            .background(
                RoshiTheme.controlFill(colorScheme),
                in: RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
                    .stroke(RoshiTheme.input(colorScheme), lineWidth: 1)
            }
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(isEnabled)
        .focusEffectDisabled()
        .background(anchorReader)
        .onDisappear { menus.close(id: menuID) }
        .accessibilityLabel(accessibilityLabel.isEmpty ? title : accessibilityLabel)
    }

    private var anchorReader: some View {
        GeometryReader { geo in
            Color.clear
                .onAppear { anchor = geo.frame(in: .global) }
                .onChange(of: geo.frame(in: .global)) { _, frame in
                    anchor = frame
                    menus.updateAnchor(frame, id: menuID)
                }
        }
    }

    private func toggleMenu() {
        if menus.session?.id == menuID {
            menus.close()
            return
        }
        menus.present(
            id: menuID,
            anchor: anchor,
            content: AnyView(
                RoshiMenuPanel {
                    content()
                }
            )
        )
    }
}

struct RoshiIconMenu<Content: View>: View {
    let systemName: String
    var accessibilityLabel: String = ""
    var bordered: Bool = true
    @ViewBuilder var content: () -> Content
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @SwiftUI.Environment(\.isEnabled) private var isEnabled
    @EnvironmentObject private var menus: RoshiMenuPresenter
    @State private var menuID = UUID()
    @State private var anchor = CGRect.zero

    var body: some View {
        Button {
            guard isEnabled else { return }
            toggleMenu()
        } label: {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
                .frame(width: 26, height: 26)
                .background(
                    bordered ? RoshiTheme.controlFill(colorScheme) : Color.clear,
                    in: RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
                        .stroke(bordered ? RoshiTheme.input(colorScheme) : Color.clear, lineWidth: 1)
                }
                .opacity(isEnabled ? 1 : 0.5)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(isEnabled)
        .focusEffectDisabled()
        .background(anchorReader)
        .onDisappear { menus.close(id: menuID) }
        .accessibilityLabel(accessibilityLabel)
    }

    private var anchorReader: some View {
        GeometryReader { geo in
            Color.clear
                .onAppear { anchor = geo.frame(in: .global) }
                .onChange(of: geo.frame(in: .global)) { _, frame in
                    anchor = frame
                    menus.updateAnchor(frame, id: menuID)
                }
        }
    }

    private func toggleMenu() {
        if menus.session?.id == menuID {
            menus.close()
            return
        }
        menus.present(
            id: menuID,
            anchor: anchor,
            content: AnyView(
                RoshiMenuPanel {
                    content()
                }
            )
        )
    }
}

struct RoshiMenuPanel<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @EnvironmentObject private var menus: RoshiMenuPresenter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                content()
            }
            .buttonStyle(RoshiMenuItemButtonStyle())
            .padding(4)
            .frame(minWidth: 160, alignment: .leading)
        }
        .frame(maxHeight: 280)
        .scrollIndicators(.hidden)
        .simultaneousGesture(TapGesture().onEnded { menus.close() })
    }
}

struct RoshiMenuSeparator: View {
    var body: some View {
        RoshiHairline()
            .padding(.vertical, 3)
    }
}

/// Vertical split matching the original hairline handle, not a macOS split divider.
struct RoshiSplitView<Top: View, Bottom: View>: View {
    var defaultFraction: CGFloat
    var minTop: CGFloat
    var minBottom: CGFloat
    @ViewBuilder var top: () -> Top
    @ViewBuilder var bottom: () -> Bottom
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @State private var fraction: CGFloat
    @State private var dragStart: CGFloat?

    init(
        defaultFraction: CGFloat, minTop: CGFloat, minBottom: CGFloat,
        @ViewBuilder top: @escaping () -> Top, @ViewBuilder bottom: @escaping () -> Bottom
    ) {
        self.defaultFraction = defaultFraction
        self.minTop = minTop
        self.minBottom = minBottom
        self.top = top
        self.bottom = bottom
        _fraction = State(initialValue: defaultFraction)
    }

    var body: some View {
        GeometryReader { geo in
            let handle: CGFloat = 7
            let available = max(geo.size.height - handle, 1)
            let minFraction = minTop / available
            let maxFraction = 1 - (minBottom / available)
            let clamped = min(max(fraction, minFraction), max(maxFraction, minFraction))
            let topHeight = available * clamped
            VStack(spacing: 0) {
                top()
                    .frame(width: geo.size.width, height: topHeight, alignment: .top)
                    .clipped()
                handleView
                    .frame(width: geo.size.width, height: handle)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                if dragStart == nil { dragStart = clamped }
                                let next = (dragStart ?? clamped) + gesture.translation.height / available
                                fraction = min(max(next, minFraction), max(maxFraction, minFraction))
                            }
                            .onEnded { _ in dragStart = nil }
                    )
                bottom()
                    .frame(width: geo.size.width, height: max(available - topHeight, 0), alignment: .top)
                    .clipped()
            }
        }
    }

    private var handleView: some View {
        ZStack {
            RoshiTheme.border(colorScheme).opacity(0.6)
                .frame(height: 1)
            Capsule()
                .fill(RoshiTheme.border(colorScheme))
                .frame(width: 16, height: 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                NSCursor.resizeUpDown.push()
            } else {
                NSCursor.pop()
            }
        }
        .accessibilityLabel(L10n.string("common.resizePanels"))
    }
}

/// Horizontal split matching the original hairline handle, not a macOS split divider.
struct RoshiHSplitView<Leading: View, Trailing: View>: View {
    var defaultLeading: CGFloat
    var minLeading: CGFloat
    var minTrailing: CGFloat
    @ViewBuilder var leading: () -> Leading
    @ViewBuilder var trailing: () -> Trailing
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @State private var leadingWidth: CGFloat
    @State private var dragStart: CGFloat?

    init(
        defaultLeading: CGFloat, minLeading: CGFloat, minTrailing: CGFloat,
        @ViewBuilder leading: @escaping () -> Leading, @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.defaultLeading = defaultLeading
        self.minLeading = minLeading
        self.minTrailing = minTrailing
        self.leading = leading
        self.trailing = trailing
        _leadingWidth = State(initialValue: defaultLeading)
    }

    var body: some View {
        GeometryReader { geo in
            let handle: CGFloat = 7
            let available = max(geo.size.width - handle, 1)
            let maxLeading = max(available - minTrailing, minLeading)
            let clamped = min(max(leadingWidth, minLeading), maxLeading)
            HStack(spacing: 0) {
                leading()
                    .frame(width: clamped, height: geo.size.height, alignment: .topLeading)
                    .clipped()
                handleView
                    .frame(width: handle, height: geo.size.height)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { gesture in
                                if dragStart == nil { dragStart = clamped }
                                let next = (dragStart ?? clamped) + gesture.translation.width
                                leadingWidth = min(max(next, minLeading), maxLeading)
                            }
                            .onEnded { _ in dragStart = nil }
                    )
                trailing()
                    .frame(width: max(available - clamped, 0), height: geo.size.height, alignment: .topLeading)
                    .clipped()
            }
        }
    }

    private var handleView: some View {
        ZStack {
            RoshiTheme.border(colorScheme).opacity(0.6)
                .frame(width: 1)
            Capsule()
                .fill(RoshiTheme.border(colorScheme))
                .frame(width: 2, height: 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                NSCursor.resizeLeftRight.push()
            } else {
                NSCursor.pop()
            }
        }
        .accessibilityLabel(L10n.string("common.resizePanels"))
    }
}

/// Request/Eval switch matching the original muted pill, not a system segmented control.
struct PillToggle<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]
    var accessibilityLabel: String = ""
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let selected = selection == value
                Button {
                    selection = value
                } label: {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(
                            selected
                                ? RoshiTheme.foreground(colorScheme) : RoshiTheme.mutedForeground(colorScheme)
                        )
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 8)
                        .frame(minWidth: 44, minHeight: 24)
                        .background(
                            selected ? RoshiTheme.background(colorScheme) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                        )
                        .shadow(color: selected ? Color.black.opacity(0.06) : .clear, radius: 1, y: 0.5)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(
            RoshiTheme.muted(colorScheme),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(RoshiTheme.border(colorScheme), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// Compact checkbox matching the original request controls, not a macOS checkbox.
struct RoshiCheckboxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        RoshiCheckboxToggle(configuration: configuration)
    }
}

private struct RoshiCheckboxToggle: View {
    let configuration: ToggleStyleConfiguration
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(
                            configuration.isOn
                                ? RoshiTheme.primary(colorScheme) : RoshiTheme.card(colorScheme)
                        )
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .stroke(
                            configuration.isOn
                                ? RoshiTheme.primary(colorScheme) : RoshiTheme.mutedForeground(colorScheme),
                            lineWidth: 1
                        )
                    if configuration.isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(RoshiTheme.primaryForeground(colorScheme))
                    }
                }
                .frame(width: 14, height: 14)
                configuration.label
                    .font(.system(size: 12))
                    .foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .opacity(isEnabled ? 1 : 0.55)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// Pill switch matching the original settings control, not a macOS switch.
struct RoshiSwitchToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        RoshiSwitchToggle(configuration: configuration)
    }
}

private struct RoshiSwitchToggle: View {
    let configuration: ToggleStyleConfiguration
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            Capsule()
                .fill(
                    configuration.isOn
                        ? RoshiTheme.primary(colorScheme) : RoshiTheme.mutedForeground(colorScheme).opacity(0.3)
                )
                .frame(width: 40, height: 24)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle()
                        .fill(RoshiTheme.background(colorScheme))
                        .frame(width: 20, height: 20)
                        .shadow(color: Color.black.opacity(0.12), radius: 1, y: 0.5)
                        .padding(2)
                }
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .opacity(isEnabled ? 1 : 0.55)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// Thin parameter slider matching the original control: muted track, near-black fill, small thumb.
struct RoshiSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var accessibilityLabel: String = ""
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let span = range.upperBound - range.lowerBound
            let fraction = span == 0 ? 0 : (value - range.lowerBound) / span
            let clamped = min(max(fraction, 0), 1)
            let thumb: CGFloat = 12
            let travel = max(width - thumb, 1)
            let x = CGFloat(clamped) * travel
            let fillWidth = min(width, x + thumb / 2)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(RoshiTheme.muted(colorScheme))
                    .frame(width: width, height: 4)
                Capsule()
                    .fill(RoshiTheme.primary(colorScheme))
                    .frame(width: fillWidth, height: 4)
                    .fixedSize()
                Circle()
                    .fill(Color.white)
                    .overlay {
                        Circle().stroke(RoshiTheme.mutedForeground(colorScheme), lineWidth: 1)
                    }
                    .shadow(color: Color.black.opacity(0.08), radius: 0.5, y: 0.5)
                    .frame(width: thumb, height: thumb)
                    .offset(x: x)
            }
            .frame(width: width, height: geo.size.height, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled, span > 0 else { return }
                        let next = min(max((gesture.location.x - thumb / 2) / travel, 0), 1)
                        value = range.lowerBound + Double(next) * span
                    }
            )
        }
        .frame(minWidth: 72, maxWidth: .infinity, minHeight: 18, maxHeight: 18)
        .opacity(isEnabled ? 1 : 0.55)
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(Text(value, format: .number.precision(.fractionLength(2))))
        .accessibilityAdjustableAction { direction in
            guard isEnabled else { return }
            let span = range.upperBound - range.lowerBound
            guard span > 0 else { return }
            let step = span / 100
            switch direction {
            case .increment:
                value = min(range.upperBound, value + step)
            case .decrement:
                value = max(range.lowerBound, value - step)
            @unknown default:
                break
            }
        }
    }
}

struct RoshiPrimaryButtonStyle: ButtonStyle {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(RoshiTheme.primaryForeground(colorScheme))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoshiTheme.primary(colorScheme).opacity(configuration.isPressed ? 0.82 : 1),
                in: RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
            )
            .opacity(isEnabled ? 1 : 0.72)
    }
}

/// Outline button matching the original quiet control: canvas fill and a hairline border.
struct RoshiQuietButtonStyle: ButtonStyle {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(RoshiTheme.foreground(colorScheme))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                (configuration.isPressed ? RoshiTheme.muted(colorScheme) : RoshiTheme.background(colorScheme)),
                in: RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
                    .stroke(
                        colorScheme == .dark ? RoshiTheme.input(colorScheme) : RoshiTheme.border(colorScheme),
                        lineWidth: 1
                    )
            }
            .opacity(isEnabled ? 1 : 0.45)
    }
}

struct RoshiGhostIconButtonStyle: ButtonStyle {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 28, height: 28)
            .background(
                configuration.isPressed ? RoshiTheme.muted(colorScheme) : Color.clear,
                in: RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
            )
            .opacity(isEnabled ? 1 : 0.5)
    }
}

struct RoshiMenuItemButtonStyle: ButtonStyle {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12))
            .foregroundStyle(RoshiTheme.foreground(colorScheme))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                configuration.isPressed || hovering ? RoshiTheme.muted(colorScheme) : Color.clear,
                in: RoundedRectangle(cornerRadius: 4, style: .continuous)
            )
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

/// Compact shortcut chip matching the original command palette keys.
struct RoshiShortcutKeys: View {
    let shortcut: String
    var onPrimary = false
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(
                        onPrimary
                            ? RoshiTheme.primaryForeground(colorScheme).opacity(0.82)
                            : RoshiTheme.mutedForeground(colorScheme)
                    )
                    .padding(.horizontal, 4)
                    .frame(minWidth: 16, minHeight: 16)
                    .background(
                        onPrimary
                            ? RoshiTheme.primaryForeground(colorScheme).opacity(0.14)
                            : RoshiTheme.muted(colorScheme),
                        in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(
                                onPrimary
                                    ? RoshiTheme.primaryForeground(colorScheme).opacity(0.22)
                                    : RoshiTheme.border(colorScheme),
                                lineWidth: 1
                            )
                    }
            }
        }
        .accessibilityHidden(true)
    }

    private var keys: [String] {
        let modifiers = CharacterSet(charactersIn: "⌘⌥⌃⇧")
        if shortcut.unicodeScalars.contains(where: { modifiers.contains($0) }) {
            return shortcut.map(String.init)
        }
        return [shortcut]
    }
}

struct RoshiHairline: View {
    var axis: Axis = .horizontal
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(RoshiTheme.border(colorScheme))
            .frame(width: axis == .vertical ? 1 : nil, height: axis == .horizontal ? 1 : nil)
    }
}

struct SidebarCanvas: View {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        RoshiTheme.sidebar(colorScheme)
    }
}

extension View {
    func roshiCanvas() -> some View {
        modifier(RoshiCanvasModifier())
    }

    func roshiField() -> some View {
        modifier(RoshiFieldModifier())
    }

    func roshiInput() -> some View {
        textFieldStyle(.plain)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .roshiField()
    }

    func roshiPlainList() -> some View {
        self
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
    }

    func roshiScroll() -> some View {
        scrollIndicators(.hidden)
    }

    func roshiMuted() -> some View {
        modifier(RoshiMutedModifier())
    }

    func roshiCard() -> some View {
        modifier(RoshiCardModifier())
    }
}

private struct RoshiMutedModifier: ViewModifier {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.foregroundStyle(RoshiTheme.mutedForeground(colorScheme))
    }
}

private struct RoshiCanvasModifier: ViewModifier {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .foregroundStyle(RoshiTheme.foreground(colorScheme))
            .background(RoshiTheme.background(colorScheme))
            .tint(RoshiTheme.primary(colorScheme))
            // macOS draws a heavy system focus ring that the original Cursor-style chrome does not use.
            .focusEffectDisabled()
    }
}

private struct RoshiFieldModifier: ViewModifier {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background(
                RoshiTheme.controlFill(colorScheme),
                in: RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: RoshiTheme.radius, style: .continuous)
                    .stroke(RoshiTheme.input(colorScheme), lineWidth: 1)
            }
    }
}

private struct RoshiCardModifier: ViewModifier {
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoshiTheme.muted(colorScheme).opacity(colorScheme == .dark ? 0.45 : 0.55),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(RoshiTheme.border(colorScheme).opacity(0.7), lineWidth: 1)
            }
    }
}
