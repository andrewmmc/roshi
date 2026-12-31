import AppKit
import SwiftUI

/// Font size, line height, weight, and tracking from the web styles.
struct TextStyle: Sendable {
    var size: CGFloat
    var lineHeight: CGFloat
    var weight: Font.Weight = .regular
    var tracking: CGFloat = 0
    var isMonospaced = false

    /// `text-[11px]`, the size for metadata and uppercase labels.
    static let caption = TextStyle(size: 11, lineHeight: 15.714)
    /// `text-xs`
    static let small = TextStyle(size: 12, lineHeight: 16)
    /// `text-[0.8rem]`, the size inside small buttons.
    static let button = TextStyle(size: 12.8, lineHeight: 18.286)
    /// `text-[13px]`
    static let body = TextStyle(size: 13, lineHeight: 18.571)
    /// `text-sm`
    static let regular = TextStyle(size: 14, lineHeight: 20)
    /// `text-[15px]`
    static let heading = TextStyle(size: 15, lineHeight: 21.429)
    /// `text-base`
    static let large = TextStyle(size: 16, lineHeight: 24)
    /// Uppercase group labels.
    static let label = TextStyle(size: 11, lineHeight: 15.714, weight: .medium, tracking: 0.275)

    var medium: TextStyle { weight(.medium) }
    var semibold: TextStyle { weight(.semibold) }
    var mono: TextStyle { with { $0.isMonospaced = true } }
    /// `leading-none`
    var solid: TextStyle { lineHeight(size) }
    /// `leading-snug`
    var snug: TextStyle { lineHeight(size * 1.375) }
    /// `leading-relaxed`
    var relaxed: TextStyle { lineHeight(size * 1.625) }

    func weight(_ weight: Font.Weight) -> TextStyle { with { $0.weight = weight } }
    func lineHeight(_ height: CGFloat) -> TextStyle { with { $0.lineHeight = height } }
    func tracking(em: CGFloat) -> TextStyle { with { $0.tracking = $0.size * em } }

    private func with(_ change: (inout TextStyle) -> Void) -> TextStyle {
        var copy = self
        change(&copy)
        return copy
    }

    var font: Font { Font(nsFont as CTFont) }

    var nsFont: NSFont {
        guard !isMonospaced else { return .monospacedSystemFont(ofSize: size, weight: nsWeight) }
        let font = NSFont.systemFont(ofSize: size, weight: nsWeight)
        guard let cssWeight else { return font }
        let descriptor = font.fontDescriptor.addingAttributes([Self.variation: [Self.weightAxis: cssWeight]])
        return NSFont(descriptor: descriptor, size: size) ?? font
    }

    private var nsWeight: NSFont.Weight {
        switch weight {
        case .medium: .medium
        case .semibold: .semibold
        case .bold: .bold
        case .heavy: .heavy
        default: .regular
        }
    }

    /// CSS weights where AppKit picks another point on the font's weight axis. Medium is 510 there and semibold 590,
    /// which makes every label slightly wider than on the web.
    private var cssWeight: Int? {
        switch weight {
        case .medium: 500
        case .semibold: 600
        default: nil
        }
    }

    private static let variation = NSFontDescriptor.AttributeName(kCTFontVariationAttribute as String)
    private static let weightAxis = 0x7767_6874  // "wght"

    /// Padding that turns SwiftUI's line box into the web one. SwiftUI rounds the ascent up to a whole point
    /// before it places the baseline, so the difference moves into the top inset.
    var lineInsets: EdgeInsets {
        let font = NSFont.systemFont(ofSize: size)
        let ascent = font.ascender
        let naturalHeight = ascent.rounded() + (-font.descender).rounded(.up)
        let top = (lineHeight - (ascent - font.descender)) / 2 + ascent - ascent.rounded()
        return EdgeInsets(top: top, leading: 0, bottom: lineHeight - naturalHeight - top, trailing: 0)
    }

    /// Extra space per line needed to reach `lineHeight`. Negative when the web line box is tighter than the font.
    var leading: CGFloat { lineInsets.top + lineInsets.bottom }

    func width(of text: String) -> CGFloat {
        attributed(text).size().width
    }

    /// Breaks `text` where a browser does. SwiftUI moves extra words down to avoid a short last line.
    func filled(_ text: String, width: CGFloat) -> String {
        let source = text as NSString
        let typesetter = CTTypesetterCreateWithAttributedString(attributed(text))
        var lines: [String] = []
        var start = 0
        while start < source.length {
            let count = max(CTTypesetterSuggestLineBreak(typesetter, start, Double(width)), 1)
            lines.append(
                source.substring(with: NSRange(location: start, length: count)).trimmingCharacters(
                    in: .whitespacesAndNewlines))
            start += count
        }
        return lines.joined(separator: "\n")
    }

    private func attributed(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: nsFont, .kern: tracking])
    }
}

extension View {
    /// Applies a web text style, including its line box, so stacked text lands on the same pixels.
    func textStyle(_ style: TextStyle) -> some View {
        font(style.font)
            .tracking(style.tracking)
            .lineSpacing(max(style.leading, 0))
            .padding(style.lineInsets)
    }

    func textStyle(_ style: TextStyle, _ color: Color) -> some View {
        textStyle(style).foregroundStyle(color)
    }
}

/// A one-line label at its exact width. SwiftUI rounds each text up to a whole pixel, and along a row of tabs or
/// buttons those fractions add up to visible drift.
struct LineText: View {
    var text: String
    var style: TextStyle

    init(_ text: String, _ style: TextStyle) {
        self.text = text
        self.style = style
    }

    var body: some View {
        Text(text).textStyle(style).fixedSize().frame(width: style.width(of: text))
    }
}
