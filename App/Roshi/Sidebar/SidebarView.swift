import RoshiKit
import SwiftUI

struct SidebarView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            SidebarHeader(model: model)
            if model.ui.mainView == .eval {
                EvalRunsList(model: model)
            } else if model.ui.sidebarSection == .collections {
                CollectionsList(model: model)
            } else {
                HistoryList(model: model)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.sidebar)
    }
}

/// App name and window actions.
private struct SidebarHeader: View {
    var model: AppModel
    @State private var isTitleHovered = false

    var body: some View {
        PanelHeader(spacing: 4, border: Palette.sidebarBorder.opacity(0.7)) {
            Button {
                model.ui.aboutOpen = true
            } label: {
                Text(verbatim: "Roshi")
                    .textStyle(
                        .body.medium.lineHeight(19.5).tracking(em: -0.025),
                        isTitleHovered ? Palette.foreground : Palette.foreground.opacity(0.8)
                    )
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isTitleHovered = $0 }
            .help(L10n.string("about.title"))
            Spacer(minLength: 0)
            HStack(spacing: 2) {
                IconButton(icon: .panelLeftClose, tooltip: L10n.string("navigation.collapseSidebar")) {
                    model.ui.sidebarCollapsed = true
                }
                IconButton(icon: .settings, tooltip: L10n.string("settings.title")) {
                    model.ui.setSettingsOpen(true, page: .general)
                }
                IconButton(icon: .keyboard, tooltip: L10n.string("navigation.keyboardShortcuts"), shortcut: "?") {
                    model.ui.shortcutsOpen = true
                }
                IconButton(icon: .filePlus, tooltip: L10n.string("navigation.newRequest"), shortcut: "⌘⇧N") {
                    model.requestNewRequest()
                }
            }
        }
    }
}

/// The 44px header each list shares: section tabs, then that list's actions.
struct SidebarListHeader<Actions: View>: View {
    @Bindable var model: AppModel
    @ViewBuilder var actions: Actions

    var body: some View {
        PanelHeader(spacing: 0, border: Palette.sidebarBorder) {
            if model.ui.mainView == .eval {
                LineTabs(
                    selection: .constant(SidebarSection.evals),
                    options: [TabOption(value: .evals, title: L10n.string("navigation.collections"))], inset: 0)
            } else {
                LineTabs(
                    selection: section,
                    options: [
                        TabOption(value: .history, title: L10n.string("navigation.history")),
                        TabOption(value: .collections, title: L10n.string("navigation.collections")),
                    ], inset: 0)
            }
            Spacer(minLength: 0)
            actions
        }
    }

    private var section: Binding<SidebarSection> {
        Binding(
            get: { model.ui.sidebarSection == .collections ? .collections : .history },
            set: { model.ui.sidebarSection = $0 })
    }
}
