import RoshiKit
import SwiftUI

struct ParameterSectionHeader: View {
    var title: String

    var body: some View {
        HStack(spacing: 8) {
            LineText(title.uppercased(), .label).foregroundStyle(Palette.mutedForeground.opacity(0.5))
            Hairline(color: Palette.border.opacity(0.5))
        }
        .padding(.top, 8)
        .padding(.bottom, 2)
    }
}

struct ParameterLabel: View {
    var title: String
    var opacity: Double = 1

    var body: some View {
        Text(title).textStyle(.small.medium.solid, Palette.mutedForeground.opacity(opacity)).lineLimit(1)
    }
}

/// A parameter that is sent only when its checkbox is on.
struct SliderRow: View {
    var parameter: SliderParameter
    var support: ParameterSupport

    var body: some View {
        let isEnabled = support.isEnabled(parameter.optionalKey)
        let canEdit = support.canEdit(parameter)
        let isActive = canEdit && isEnabled.wrappedValue
        let value = support.value(parameter)
        let range = support.range(parameter)
        let help =
            support.disabledReason(parameter)
            ?? (isActive ? "" : L10n.string("request.enableParamHint", ["label": parameter.title]))
        VStack(spacing: 4) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Checkbox(
                        isOn: isEnabled,
                        accessibilityLabel: L10n.string("request.includeParamAria", ["label": parameter.title])
                    )
                    .disabled(!canEdit)
                    ParameterLabel(title: parameter.title, opacity: isActive ? 1 : 0.4).help(help)
                    InfoTooltip(text: parameter.info)
                }
                Spacer(minLength: 0)
                NumberInput(
                    value: value, range: range, step: parameter.step, decimals: parameter.decimals,
                    accessibilityLabel: parameter.title
                )
                .disabled(!isActive)
                .help(help)
            }
            ParameterSlider(
                value: value, range: range, step: parameter.step,
                accessibilityLabel: L10n.string("request.paramSliderAria", ["label": parameter.title])
            )
            .disabled(!isActive)
        }
    }
}

struct CheckboxRow: View {
    var title: String
    var info: String
    @Binding var isOn: Bool
    var disabledReason: String?

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ParameterLabel(title: title, opacity: disabledReason == nil ? 1 : 0.4)
                    .contentShape(Rectangle())
                    .onTapGesture { if disabledReason == nil { isOn.toggle() } }
                InfoTooltip(text: info)
            }
            Spacer(minLength: 0)
            Checkbox(isOn: $isOn, accessibilityLabel: title).disabled(disabledReason != nil)
        }
        .help(disabledReason ?? "")
    }
}

struct LevelRow: View {
    var title: String
    var info: String
    @Binding var level: String
    var support: LevelSupport

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                ParameterLabel(title: title)
                InfoTooltip(text: info)
            }
            Spacer(minLength: 0)
            SelectField(
                selection: Binding(
                    get: { support.levels.contains(level) ? level : support.defaultLevel }, set: { level = $0 }),
                options: support.levels.map { ($0, Self.levelTitle($0)) }, height: 28, radius: Radius.medium,
                accessibilityLabel: title
            )
            .frame(width: 112)
        }
    }

    private static let knownLevels: Set<String> = [
        "none", "minimal", "low", "medium", "high", "xhigh", "max", "standard", "pro",
    ]

    private static func levelTitle(_ level: String) -> String {
        knownLevels.contains(level)
            ? L10n.string("request.level" + level.prefix(1).uppercased() + level.dropFirst()) : level
    }
}

struct ParameterResetButton: View {
    var action: () -> Void

    var body: some View {
        Button(L10n.string("request.resetToDefaults"), action: action)
            .buttonStyle(ActionButtonStyle(variant: .ghost, size: .small))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 4)
    }
}

/// The 11px "i" beside a parameter name.
struct InfoTooltip: View {
    var text: String
    @State private var isHovered = false

    var body: some View {
        Canvas { context, size in
            let unit = size.width / 12
            let shading = GraphicsContext.Shading.foreground
            context.stroke(
                Path(ellipseIn: CGRect(x: 0.5 * unit, y: 0.5 * unit, width: 11 * unit, height: 11 * unit)),
                with: shading, lineWidth: unit)
            var stem = Path()
            stem.move(to: CGPoint(x: 6 * unit, y: 5.5 * unit))
            stem.addLine(to: CGPoint(x: 6 * unit, y: 8.5 * unit))
            context.stroke(stem, with: shading, style: StrokeStyle(lineWidth: unit, lineCap: .round))
            context.fill(
                Path(ellipseIn: CGRect(x: 5.4 * unit, y: 2.9 * unit, width: 1.2 * unit, height: 1.2 * unit)),
                with: shading)
        }
        .foregroundStyle(Palette.mutedForeground.opacity(isHovered ? 1 : 0.4))
        .frame(width: 11, height: 11)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .tooltip(text, edge: .trailing, delay: .milliseconds(300), maxWidth: 240)
        .accessibilityElement()
        .accessibilityLabel(L10n.string("request.moreInformation"))
        .accessibilityHint(text)
    }
}
