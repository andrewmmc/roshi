import AppKit
import RoshiKit
import SwiftUI

extension ThemePreference {
    var colorScheme: ColorScheme { self == .dark ? .dark : .light }
}

/// Gives the title bar the app background and keeps AppKit's appearance in step with the stored theme.
struct WindowChrome: NSViewRepresentable {
    var scheme: ColorScheme

    func makeNSView(context: Context) -> ChromeView { ChromeView() }

    func updateNSView(_ view: ChromeView, context: Context) {
        view.scheme = scheme
        view.apply()
    }

    final class ChromeView: NSView {
        var scheme = ColorScheme.light

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            apply()
        }

        func apply() {
            let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            // Reading the window's appearance back into SwiftUI would otherwise keep it in dark mode.
            NSApp.appearance = appearance
            guard let window else { return }
            window.appearance = appearance
            window.titlebarAppearsTransparent = true
            window.backgroundColor = NSColor(Palette.background)
        }
    }
}
