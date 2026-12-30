import RoshiKit
import SwiftUI

struct ProxySettings: View {
    var model: AppModel
    @State private var draft = ProxyConfig()
    @State private var status = Status.editing

    private enum Status: Equatable {
        case editing, saving, saved
        case failed(String)
    }

    var body: some View {
        SettingsPageLayout(
            title: L10n.string("settings.proxy"), description: L10n.string("settings.proxyDescription")
        ) {
            ScrollArea {
                VStack(alignment: .leading, spacing: 16) {
                    field(
                        "HTTP_PROXY", $draft.httpProxy, "http://proxy.example:8080", "settings.httpProxyDescription")
                    field(
                        "HTTPS_PROXY", $draft.httpsProxy, "http://proxy.example:8080",
                        "settings.httpsProxyDescription")
                    field(
                        "NO_PROXY", $draft.noProxy, "localhost,127.0.0.1,.internal.example",
                        "settings.noProxyDescription")
                    if case .failed(let message) = status {
                        Text(message).textStyle(.small, Palette.destructive)
                    }
                    HStack(spacing: 12) {
                        Button(L10n.string(status == .saving ? "common.saving" : "settings.saveProxySettings")) {
                            Task { await save() }
                        }
                        .buttonStyle(ActionButtonStyle(size: .small))
                        .disabled(status == .saving)
                        if status == .saved {
                            Text(L10n.string("settings.proxySaved")).textStyle(.small, Palette.mutedForeground)
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
        }
        .onAppear { draft = model.proxy.config }
        .onChange(of: draft) { _, draft in
            if draft != model.proxy.config { status = .editing }
        }
    }

    private func field(
        _ name: String, _ text: Binding<String>, _ placeholder: String, _ helpKey: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).textStyle(.small.medium, Palette.foreground).padding(.top, 3).padding(.bottom, 1)
            TextInput(placeholder: placeholder, text: text, accessibilityLabel: name)
            Text(L10n.string(helpKey)).textStyle(.caption, Palette.mutedForeground).padding(.top, 6)
        }
    }

    private func save() async {
        for (name, url) in [("HTTP_PROXY", draft.httpProxy), ("HTTPS_PROXY", draft.httpsProxy)]
        where !ProxyConfig.isValidProxyURL(url) {
            status = .failed(L10n.string("settings.invalidProxyUrl", ["name": name]))
            return
        }
        status = .saving
        do {
            try await model.proxy.save(draft)
            draft = model.proxy.config
            model.reloadCatalogSession()
            status = .saved
        } catch {
            status = .failed(L10n.string("settings.proxySaveFailed"))
        }
    }
}
