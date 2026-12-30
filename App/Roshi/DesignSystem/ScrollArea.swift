import AppKit
import SwiftUI

/// Vertical scroll view with the web's slim, always-visible thumb instead of the system scroller.
struct ScrollArea<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var scroller = ScrollObserver()

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .background(ScrollProbe(observer: scroller))
        }
        .scrollIndicators(.never)
        .overlay(alignment: .topTrailing) { ScrollThumb(scroller: scroller) }
        .environment(scroller)
    }
}

/// Position of the enclosing `ScrollArea`.
@MainActor @Observable
final class ScrollObserver {
    private(set) var offset: CGFloat = 0
    private(set) var contentHeight: CGFloat = 0
    private(set) var viewportHeight: CGFloat = 0
    @ObservationIgnored private weak var scrollView: NSScrollView?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    var distanceFromBottom: CGFloat { contentHeight - viewportHeight - offset }

    func attach(to scrollView: NSScrollView) {
        guard self.scrollView !== scrollView else { return update() }
        detach()
        self.scrollView = scrollView
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.contentView.postsFrameChangedNotifications = true
        scrollView.documentView?.postsFrameChangedNotifications = true
        observe(NSView.boundsDidChangeNotification, scrollView.contentView)
        observe(NSView.frameDidChangeNotification, scrollView.contentView)
        observe(NSView.frameDidChangeNotification, scrollView.documentView)
        update()
    }

    func detach() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        scrollView = nil
    }

    func scroll(to offset: CGFloat) {
        guard let scrollView else { return }
        let target = min(max(offset, 0), max(contentHeight - viewportHeight, 0))
        scrollView.contentView.scroll(to: NSPoint(x: scrollView.contentView.bounds.minX, y: target))
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    func scrollToBottom() { scroll(to: contentHeight) }

    private func observe(_ name: Notification.Name, _ object: NSView?) {
        observers.append(
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            })
    }

    private func update() {
        guard let scrollView else { return }
        let next = (
            scrollView.contentView.bounds.minY, scrollView.documentView?.frame.height ?? 0,
            scrollView.contentView.bounds.height
        )
        // Layout can report the same values many times, and each write would redraw the thumb.
        if offset != next.0 { offset = next.0 }
        if contentHeight != next.1 { contentHeight = next.1 }
        if viewportHeight != next.2 { viewportHeight = next.2 }
    }
}

private struct ScrollProbe: NSViewRepresentable {
    var observer: ScrollObserver

    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.observer = observer
        return view
    }

    func updateNSView(_ view: ProbeView, context: Context) { view.attach() }

    static func dismantleNSView(_ view: ProbeView, coordinator: ()) { view.observer?.detach() }

    final class ProbeView: NSView {
        var observer: ScrollObserver?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attach()
        }

        func attach() {
            DispatchQueue.main.async { [weak self] in
                guard let self, let scrollView = enclosingScrollView else { return }
                observer?.attach(to: scrollView)
            }
        }
    }
}

private struct ScrollThumb: View {
    var scroller: ScrollObserver
    @State private var dragStart: CGFloat?

    var body: some View {
        let track = scroller.viewportHeight - 2
        if scroller.contentHeight > scroller.viewportHeight + 1, track > 0 {
            let ratio = track / scroller.contentHeight
            let height = max(scroller.viewportHeight * ratio, 16)
            let travel = track - height
            let overflow = scroller.contentHeight - scroller.viewportHeight
            Capsule().fill(Palette.border.opacity(0.7))
                .frame(width: 7, height: height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { gesture in
                            let start = dragStart ?? scroller.offset
                            dragStart = start
                            scroller.scroll(to: start + gesture.translation.height * overflow / max(travel, 1))
                        }
                        .onEnded { _ in dragStart = nil }
                )
                .padding(1)
                .offset(y: travel * min(max(scroller.offset / overflow, 0), 1))
                .accessibilityHidden(true)
        }
    }
}
