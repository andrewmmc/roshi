import SwiftUI

/// A 12px native-looking checkbox with an optional 12px label.
struct Checkbox: View {
    @Binding var isOn: Bool
    var title: String?
    var titleColor = Palette.mutedForeground
    var spacing: CGFloat = 6
    var accessibilityLabel: String
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(spacing: spacing) {
                box
                if let title { LineText(title, .small).foregroundStyle(titleColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(BareButtonStyle())
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isOn ? "1" : "0")
        .accessibilityAddTraits(.isToggle)
    }

    private var box: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(isOn ? Self.checkedFill : Self.fill)
            .overlay { if !isOn { RoundedRectangle(cornerRadius: 4).strokeBorder(Self.border, lineWidth: 1.5) } }
            .overlay { if isOn { IconView(.check, size: 10).foregroundStyle(.white) } }
            .frame(width: 12, height: 12)
            .opacity(isEnabled ? 1 : 0.5)
    }

    // WebKit draws its own checkbox the same way in both themes.
    private static let fill = Color.white
    private static let border = Color.black.opacity(0.5)
    private static let checkedFill = Color(red: 0, green: 0.478, blue: 1)
}

/// The settings switch.
struct Switch: View {
    @Binding var isOn: Bool
    var accessibilityLabel: String
    @SwiftUI.Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.15)) { isOn.toggle() }
        } label: {
            Capsule()
                .fill(isOn ? Palette.primary : Palette.mutedForeground.opacity(0.3))
                .frame(width: 40, height: 24)
                .overlay(alignment: .leading) {
                    Circle().fill(Palette.background).frame(width: 20, height: 20)
                        .shadow(color: .black.opacity(0.1), radius: 1.5, y: 1)
                        .padding(.leading, isOn ? 19 : 3)
                }
        }
        .buttonStyle(BareButtonStyle())
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(isOn ? "1" : "0")
        .accessibilityAddTraits(.isToggle)
    }
}

/// Parameter slider: 4px track and a 12px thumb that stays inside the track ends.
struct ParameterSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var accessibilityLabel: String
    @SwiftUI.Environment(\.isEnabled) private var isEnabled
    @State private var isActive = false

    private let thumb: CGFloat = 12
    private let track: CGFloat = 4

    var body: some View {
        GeometryReader { geometry in
            let travel = max(geometry.size.width - thumb, 1)
            let span = max(range.upperBound - range.lowerBound, .ulpOfOne)
            let offset = travel * min(max((value - range.lowerBound) / span, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.muted).frame(height: track)
                Capsule().fill(Palette.primary).frame(width: offset + thumb / 2, height: track)
                Circle().fill(.white)
                    .overlay { Circle().strokeBorder(Palette.ring) }
                    .background {
                        if isActive { Circle().fill(Palette.ring.opacity(0.5)).padding(-3) }
                    }
                    .frame(width: thumb, height: thumb)
                    .offset(x: offset)
            }
            .contentShape(Rectangle().inset(by: -4))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        isActive = true
                        let fraction = min(max((gesture.location.x - thumb / 2) / travel, 0), 1)
                        update(range.lowerBound + fraction * span)
                    }
                    .onEnded { _ in isActive = false }
            )
        }
        .frame(height: thumb)
        // The web row is only as tall as the track, so the thumb hangs over both sides.
        .padding(.vertical, (track - thumb) / 2)
        .compositingGroup()
        .opacity(isEnabled ? 1 : 0.5)
        .allowsHitTesting(isEnabled)
        .accessibilityElement()
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(Text(value, format: .number.precision(.fractionLength(0...2))))
        .accessibilityAdjustableAction { direction in
            guard isEnabled else { return }
            update(value + (direction == .increment ? step : -step))
        }
    }

    private func update(_ next: Double) {
        let snapped = range.lowerBound + ((next - range.lowerBound) / step).rounded() * step
        value = min(max(snapped, range.lowerBound), range.upperBound)
    }
}
