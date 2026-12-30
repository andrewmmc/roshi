import AppKit
import RoshiKit
import SwiftUI

struct AboutDialog: View {
    var model: AppModel

    var body: some View {
        DialogCard(title: L10n.string("about.title"), onClose: close) {
            VStack(alignment: .leading, spacing: 16) {
                identity
                Hairline()
                Text(TextStyle.regular.filled(L10n.string("about.tagline"), width: DialogMetrics.contentWidth))
                    .textStyle(.regular, Palette.mutedForeground)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Hairline()
                links
                Text(verbatim: "© 2026 Andrew Mok").textStyle(.small, Palette.mutedForeground)
            }
        } footer: {
            Button(L10n.string("common.close"), action: close)
                .buttonStyle(ActionButtonStyle(variant: .outline))
        }
    }

    private var identity: some View {
        VStack(spacing: 12) {
            Image(.appMark)
                .resizable()
                .interpolation(.high)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: Radius.extraLarge))
                .accessibilityHidden(true)
            VStack(spacing: 0) {
                Text(L10n.string("about.appName")).textStyle(.regular.semibold, Palette.foreground)
                Text(versionLine).textStyle(.small, Palette.mutedForeground)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var links: some View {
        VStack(alignment: .leading, spacing: 8) {
            AboutLink(icon: .rocket, title: L10n.string("about.gettingStarted")) {
                model.ui.checklistOpen = true
                close()
            }
            AboutLink(icon: .externalLink, title: L10n.string("about.website")) { open("https://roshi.mmc.dev") }
            AboutLink(icon: .externalLink, title: L10n.string("about.privacyPolicy")) {
                open("https://roshi.mmc.dev/privacy")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func close() { model.ui.aboutOpen = false }

    private func open(_ address: String) {
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    private var versionLine: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let commit =
            Bundle.main.url(forResource: "RoshiGitCommit", withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return commit.isEmpty ? "v\(version)" : "v\(version) (\(commit))"
    }
}

private struct AboutLink: View {
    var icon: Icon
    var title: String
    var action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                IconView(icon).foregroundStyle(Palette.mutedForeground)
                Text(title).textStyle(.regular, isHovered ? Palette.primary : Palette.foreground)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
