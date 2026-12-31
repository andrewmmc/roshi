import AppKit
import RoshiKit
import SwiftUI

/// Stacked panels with the web resize handle: a 1px line carrying a small grip.
struct StackedSplitView<Top: View, Bottom: View>: View {
    var minTopFraction: CGFloat
    var minBottomFraction: CGFloat
    @ViewBuilder var top: Top
    @ViewBuilder var bottom: Bottom
    @AppStorage private var fraction: Double
    @State private var dragStart: Double?

    init(
        storageKey: String, defaultFraction: Double, minTopFraction: CGFloat, minBottomFraction: CGFloat,
        @ViewBuilder top: () -> Top, @ViewBuilder bottom: () -> Bottom
    ) {
        _fraction = AppStorage(wrappedValue: defaultFraction, storageKey)
        self.minTopFraction = minTopFraction
        self.minBottomFraction = minBottomFraction
        self.top = top()
        self.bottom = bottom()
    }

    var body: some View {
        GeometryReader { geometry in
            let available = max(geometry.size.height - 1, 1)
            let topHeight = (available * clamp(fraction)).rounded()
            VStack(spacing: 0) {
                top.frame(height: topHeight, alignment: .top).clipped()
                Rectangle().fill(Palette.border.opacity(0.6)).frame(height: 1)
                bottom.frame(height: available - topHeight, alignment: .top).clipped()
            }
            .frame(width: geometry.size.width)
            .overlay(alignment: .top) {
                ResizeGrip(axis: .horizontal) { translation in
                    let start = dragStart ?? clamp(fraction)
                    dragStart = start
                    fraction = clamp(start + translation / available)
                } onEnd: {
                    dragStart = nil
                }
                .offset(y: topHeight - 4)
            }
        }
    }

    private func clamp(_ value: Double) -> Double { min(max(value, minTopFraction), 1 - minBottomFraction) }
}

/// The draggable strip centered on a 1px divider.
struct ResizeGrip: View {
    /// Direction of the divider line.
    var axis: Axis
    var onDrag: (CGFloat) -> Void
    var onEnd: () -> Void

    var body: some View {
        let isHorizontal = axis == .horizontal
        Capsule().fill(Palette.border)
            .frame(width: isHorizontal ? 16 : 2, height: isHorizontal ? 2 : 16)
            .frame(maxWidth: isHorizontal ? .infinity : 9, maxHeight: isHorizontal ? 9 : .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { onDrag(isHorizontal ? $0.translation.height : $0.translation.width) }
                    .onEnded { _ in onEnd() }
            )
            .resizeCursor(isHorizontal ? .resizeUpDown : .resizeLeftRight)
            .accessibilityElement()
            .accessibilityLabel(L10n.string("common.resizePanels"))
            .accessibilityAdjustableAction { direction in
                onDrag(direction == .increment ? 24 : -24)
                onEnd()
            }
    }
}

extension View {
    func resizeCursor(_ cursor: NSCursor) -> some View {
        onContinuousHover { phase in
            switch phase {
            case .active: cursor.set()
            case .ended: NSCursor.arrow.set()
            }
        }
    }
}
