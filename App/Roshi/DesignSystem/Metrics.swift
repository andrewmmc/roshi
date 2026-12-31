import SwiftUI

/// Corner radii derived from the web theme's 6.4px base radius.
enum Radius {
    static let small: CGFloat = 3.84
    static let medium: CGFloat = 5.12
    static let large: CGFloat = 6.4
    static let extraLarge: CGFloat = 8.96
}

enum Metrics {
    /// Shared height of stacked panel headers, so the sidebar and main column align.
    static let panelHeaderHeight: CGFloat = 44
    static let iconSize: CGFloat = 14
    static let sidebarWidth: ClosedRange<CGFloat> = 240...420
    static let sidebarDefaultWidth: CGFloat = 300
    static let mainMinWidth: CGFloat = 480
    /// Below this window width the sidebar collapses on its own.
    static let sidebarCollapseWidth: CGFloat = 768
    static let toolbarCompactWidth: CGFloat = 640
}

extension View {
    /// Fills and strokes a rounded control. The stroke sits inside the bounds, like a CSS border.
    func surface(
        _ fill: Color, border: Color = .clear, radius: CGFloat = Radius.large, lineWidth: CGFloat = 1
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        return background(fill, in: shape).overlay { shape.strokeBorder(border, lineWidth: lineWidth) }
    }

    /// The `shadow-sm` used by primary buttons and the selected view toggle.
    func smallShadow(radius: CGFloat = Radius.medium) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius).fill(.black)
                .shadow(color: .black.opacity(0.1), radius: 1.5, y: 1)
                .mask(alignment: .center) { ShadowMask(radius: radius) }
        }
    }

    /// The popover card: a hairline outside the bounds and a soft drop shadow with negative spread.
    func floatingSurface(_ fill: Color = Palette.popover, radius: CGFloat = Radius.large) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        return
            background(fill, in: shape)
            .clipShape(shape)
            .overlay {
                RoundedRectangle(cornerRadius: radius + 1).strokeBorder(Palette.foreground.opacity(0.06)).padding(-1)
            }
            .background {
                ZStack {
                    shape.fill(.black).padding(3).shadow(color: .black.opacity(0.08), radius: 7.5, y: 10)
                    shape.fill(.black).padding(4).shadow(color: .black.opacity(0.08), radius: 3, y: 4)
                }
            }
    }
}

/// Keeps a shadow only outside its shape, so translucent content is not darkened by it.
private struct ShadowMask: View {
    var radius: CGFloat

    var body: some View {
        Rectangle().padding(-8)
            .overlay { RoundedRectangle(cornerRadius: radius).blendMode(.destinationOut) }
            .compositingGroup()
    }
}
