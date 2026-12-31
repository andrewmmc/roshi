import RoshiKit
import SwiftUI

/// Layout shared by the settings pages: a tinted title band, the content, and an optional footer band.
struct SettingsPageLayout<Accessory: View, Content: View, Footer: View>: View {
    var title: String
    var description: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).textStyle(.heading.medium.tracking(em: -0.025), Palette.foreground)
                    Text(description)
                        .textStyle(.small, Palette.mutedForeground)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                accessory
            }
            .settingsBand(tint: 0.2)
            .hairlineBelow()
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if Footer.self != EmptyView.self {
                HStack(spacing: 8) { footer }
                    .settingsBand(tint: 0.15)
                    .hairlineAbove()
            }
        }
    }
}

extension SettingsPageLayout where Accessory == EmptyView, Footer == EmptyView {
    init(title: String, description: String, @ViewBuilder content: () -> Content) {
        self.init(
            title: title, description: description, accessory: { EmptyView() }, content: content,
            footer: { EmptyView() })
    }
}

/// Outline Close button at the right of a settings footer.
struct SettingsCloseButton: View {
    var model: AppModel

    var body: some View {
        Button(L10n.string("common.close"), action: model.requestCloseSettings)
            .buttonStyle(ActionButtonStyle(variant: .outline))
    }
}

extension ButtonStyle where Self == ActionButtonStyle {
    /// The small gray text button at the left of a settings footer.
    static func quiet(_ foreground: Color = Palette.mutedForeground) -> ActionButtonStyle {
        ActionButtonStyle(variant: .ghost, size: .small, textStyle: .small.medium, foreground: foreground)
    }
}

extension View {
    fileprivate func settingsBand(tint: Double) -> some View {
        padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(Palette.muted.opacity(tint))
    }
}
