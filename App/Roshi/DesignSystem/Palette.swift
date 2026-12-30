import AppKit
import SwiftUI

/// A CSS `oklch()` color, so tokens can be copied from the web theme without rounding.
struct OKLCH: Sendable {
    var lightness: Double
    var chroma: Double
    var hue: Double
    var alpha: Double

    init(_ lightness: Double, _ chroma: Double, _ hue: Double, alpha: Double = 1) {
        self.lightness = lightness
        self.chroma = chroma
        self.hue = hue
        self.alpha = alpha
    }

    static func white(_ alpha: Double) -> OKLCH { OKLCH(1, 0, 0, alpha: alpha) }

    func opacity(_ factor: Double) -> OKLCH { OKLCH(lightness, chroma, hue, alpha: alpha * factor) }

    var nsColor: NSColor {
        let radians = hue * .pi / 180
        let a = chroma * cos(radians)
        let b = chroma * sin(radians)
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        return NSColor(
            srgbRed: Self.encode(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
            green: Self.encode(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
            blue: Self.encode(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s),
            alpha: alpha)
    }

    private static func encode(_ linear: Double) -> Double {
        let value = min(max(linear, 0), 1)
        return value <= 0.0031308 ? 12.92 * value : 1.055 * pow(value, 1 / 2.4) - 0.055
    }
}

/// Theme tokens. Each one resolves for the current appearance, so views never branch on the color scheme.
enum Palette {
    static let background = token(.init(0.993, 0.002, 85), .init(0.155, 0.005, 260))
    static let foreground = token(.init(0.16, 0.005, 85), .init(0.93, 0.005, 260))
    static let popover = token(.init(0.997, 0.001, 85), .init(0.185, 0.006, 260))
    static let card = popover
    static let primary = token(.init(0.22, 0.005, 85), .init(0.87, 0.005, 260))
    static let primaryForeground = token(.init(0.985, 0.002, 85), .init(0.185, 0.006, 260))
    static let secondary = token(.init(0.96, 0.004, 85), .init(0.235, 0.006, 260))
    static let muted = token(.init(0.958, 0.004, 85), .init(0.235, 0.006, 260))
    static let mutedForeground = token(.init(0.5, 0.005, 85), .init(0.62, 0.005, 260))
    static let accent = token(.init(0.958, 0.004, 85), .init(0.3, 0.006, 260))
    static let accentForeground = token(.init(0.22, 0.005, 85), .init(0.93, 0.005, 260))
    static let destructive = token(.init(0.58, 0.22, 27), .init(0.704, 0.191, 22.216))
    static let border = token(.init(0.915, 0.004, 85), .white(0.08))
    static let input = token(.init(0.915, 0.004, 85), .white(0.12))
    static let ring = token(.init(0.708, 0.005, 85), .init(0.556, 0.005, 260))

    static let sidebar = token(.init(0.982, 0.003, 85), .init(0.175, 0.006, 260))
    static let sidebarAccent = token(.init(0.948, 0.004, 85), .init(0.245, 0.006, 260))
    static let sidebarSearchFill = token(.init(0.948, 0.004, 85, alpha: 0.3), .white(0.036))
    static let sidebarBorder = token(.init(0.925, 0.003, 85), .white(0.08))

    // Fills that use a different token or opacity in each appearance.
    static let controlFill = token(.init(0.958, 0.004, 85, alpha: 0.2), .white(0.036))
    static let controlFillDisabled = token(.init(0.915, 0.004, 85, alpha: 0.5), .white(0.096))
    static let controlFillHover = token(.init(0.958, 0.004, 85, alpha: 0.5), .white(0.06))
    static let outlineFill = token(.init(0.993, 0.002, 85), .white(0.036))
    static let outlineFillHover = token(.init(0.958, 0.004, 85), .white(0.06))
    static let outlineBorder = token(.init(0.915, 0.004, 85, alpha: 0.8), .white(0.12))
    static let ghostHover = token(.init(0.958, 0.004, 85, alpha: 0.7), .init(0.235, 0.006, 260, alpha: 0.5))
    static let destructiveFill = token(
        .init(0.58, 0.22, 27, alpha: 0.1), .init(0.704, 0.191, 22.216, alpha: 0.2))
    static let destructiveFillHover = token(
        .init(0.58, 0.22, 27, alpha: 0.2), .init(0.704, 0.191, 22.216, alpha: 0.3))

    static let success = token(Tailwind.green600, Tailwind.green400)
    static let successTint = Color(Tailwind.green500)
    static let warning = token(Tailwind.amber600, Tailwind.amber400)
    static let warningText = token(Tailwind.amber700, Tailwind.amber300)
    static let warningBannerText = token(Tailwind.amber950, Tailwind.amber100)
    static let warningTint = token(Tailwind.amber500, Tailwind.amber500)
    static let rating = token(Tailwind.yellow500, Tailwind.yellow500)

    static let jsonKey = token(Tailwind.sky700, Tailwind.sky300)
    static let jsonString = token(Tailwind.emerald700, Tailwind.emerald300)
    static let jsonNumber = token(Tailwind.amber700, Tailwind.amber300)
    static let jsonLiteral = token(Tailwind.violet700, Tailwind.violet300)

    static let codeBlockFill = token(.init(0.16, 0.005, 85, alpha: 0.03), .init(0.93, 0.005, 85, alpha: 0.06))
    static let proseText = token(Tailwind.gray700, Tailwind.gray300)
    static let proseHeading = token(Tailwind.gray900, .white(1))
    static let proseBullet = token(Tailwind.gray300, Tailwind.gray600)
    static let proseCounter = token(Tailwind.gray500, Tailwind.gray400)
    static let proseRule = token(Tailwind.gray200, Tailwind.gray700)

    static let insertedText = token(Tailwind.green700, Tailwind.green300)
    static let insertedFill = token(Tailwind.green500.opacity(0.15), Tailwind.green500.opacity(0.15))
    static let deletedText = token(Tailwind.red700, Tailwind.red300)
    static let deletedFill = token(Tailwind.red500.opacity(0.15), Tailwind.red500.opacity(0.15))

    static func token(_ light: OKLCH, _ dark: OKLCH) -> Color {
        let lightColor = light.nsColor
        let darkColor = dark.nsColor
        return Color(
            nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? darkColor : lightColor
            })
    }
}

/// The Tailwind palette entries the web theme uses next to its own tokens.
enum Tailwind {
    static let red300 = OKLCH(0.808, 0.114, 19.571)
    static let red400 = OKLCH(0.704, 0.191, 22.216)
    static let red500 = OKLCH(0.637, 0.237, 25.331)
    static let red600 = OKLCH(0.577, 0.245, 27.325)
    static let red700 = OKLCH(0.505, 0.213, 27.518)
    static let amber100 = OKLCH(0.962, 0.059, 95.617)
    static let amber300 = OKLCH(0.879, 0.169, 91.605)
    static let amber400 = OKLCH(0.828, 0.189, 84.429)
    static let amber500 = OKLCH(0.769, 0.188, 70.08)
    static let amber600 = OKLCH(0.666, 0.179, 58.318)
    static let amber700 = OKLCH(0.555, 0.163, 48.998)
    static let amber900 = OKLCH(0.414, 0.112, 45.904)
    static let amber950 = OKLCH(0.279, 0.077, 45.635)
    static let yellow300 = OKLCH(0.905, 0.182, 98.111)
    static let yellow500 = OKLCH(0.795, 0.184, 86.047)
    static let yellow700 = OKLCH(0.554, 0.135, 66.442)
    static let green300 = OKLCH(0.871, 0.15, 154.449)
    static let green400 = OKLCH(0.792, 0.209, 151.711)
    static let green500 = OKLCH(0.723, 0.219, 149.579)
    static let green600 = OKLCH(0.627, 0.194, 149.214)
    static let green700 = OKLCH(0.527, 0.154, 150.069)
    static let emerald300 = OKLCH(0.845, 0.143, 164.978)
    static let emerald400 = OKLCH(0.765, 0.177, 163.223)
    static let emerald500 = OKLCH(0.696, 0.17, 162.48)
    static let emerald600 = OKLCH(0.596, 0.145, 163.225)
    static let emerald700 = OKLCH(0.508, 0.118, 165.612)
    static let sky300 = OKLCH(0.828, 0.111, 230.318)
    static let sky700 = OKLCH(0.5, 0.134, 242.749)
    static let blue300 = OKLCH(0.809, 0.105, 251.813)
    static let blue500 = OKLCH(0.623, 0.214, 259.815)
    static let blue700 = OKLCH(0.488, 0.243, 264.376)
    static let violet300 = OKLCH(0.811, 0.111, 293.571)
    static let violet700 = OKLCH(0.491, 0.27, 292.581)
    static let gray200 = OKLCH(0.928, 0.006, 264.531)
    static let gray300 = OKLCH(0.872, 0.01, 258.338)
    static let gray400 = OKLCH(0.707, 0.022, 261.325)
    static let gray500 = OKLCH(0.551, 0.027, 264.364)
    static let gray600 = OKLCH(0.446, 0.03, 256.802)
    static let gray700 = OKLCH(0.373, 0.034, 259.733)
    static let gray900 = OKLCH(0.21, 0.034, 264.665)
}

extension Color {
    init(_ color: OKLCH) { self.init(nsColor: color.nsColor) }
}
