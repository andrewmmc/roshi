import RoshiKit
import SwiftUI

/// Banner, resizable sidebar, and the main column.
struct WorkspaceView: View {
    @Bindable var model: AppModel
    @AppStorage("sidebar-width") private var sidebarWidth = Double(Metrics.sidebarDefaultWidth)
    @State private var dragStart: Double?

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                WorkspaceBanner(model: model)
                HStack(spacing: 0) {
                    if !model.ui.sidebarCollapsed {
                        SidebarView(model: model).frame(width: visibleWidth(in: geometry.size.width))
                        divider(in: geometry.size.width)
                    }
                    mainColumn
                }
            }
            .onChange(of: geometry.size.width < Metrics.sidebarCollapseWidth) { _, isNarrow in
                model.ui.sidebarCollapsed = isNarrow
            }
        }
        .background(Palette.sidebar)
    }

    private var mainColumn: some View {
        VStack(spacing: 0) {
            if model.ui.mainView == .eval { EvalView(model: model) } else { RequestView(model: model) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background)
    }

    private func divider(in total: CGFloat) -> some View {
        Hairline(axis: .vertical, color: Palette.border.opacity(0.6))
            .overlay {
                ResizeGrip(axis: .vertical) { translation in
                    let start = dragStart ?? visibleWidth(in: total)
                    dragStart = start
                    sidebarWidth = clamp(start + translation, in: total)
                } onEnd: {
                    dragStart = nil
                }
            }
            .zIndex(1)
    }

    private func visibleWidth(in total: CGFloat) -> CGFloat { clamp(sidebarWidth, in: total) }

    private func clamp(_ width: CGFloat, in total: CGFloat) -> CGFloat {
        let limits = Metrics.sidebarWidth
        let available = total - Metrics.mainMinWidth - 1
        return max(min(width, limits.upperBound, available), limits.lowerBound).rounded()
    }
}

/// The Request view: tabs, toolbar, composer, and response.
private struct RequestView: View {
    @Bindable var model: AppModel

    var body: some View {
        if model.tabs.tabs.count > 1 { TabBar(model: model) }
        RequestToolbar(model: model)
        StackedSplitView(
            storageKey: "request-split", defaultFraction: 0.4, minTopFraction: 0.2, minBottomFraction: 0.2
        ) {
            RequestComposer(model: model)
        } bottom: {
            ResponsePanel(model: model)
        }
    }
}
