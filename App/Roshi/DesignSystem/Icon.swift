import SwiftUI

/// Lucide icons used by the web app. The raw value is the asset name in `Assets.xcassets/Icons`.
enum Icon: String {
    case alertCircle = "circle-exclamation-point"
    case alertTriangle = "triangle-exclamation-point"
    case barChart = "chart-no-axes-column"
    case boxes
    case check
    case checkCircle = "circle-check"
    case chevronDown = "chevron-down"
    case chevronRight = "chevron-right"
    case chevronUp = "chevron-up"
    case circle
    case code = "code-xml"
    case copy
    case download
    case ellipsis
    case eraser
    case externalLink = "external-link"
    case eye
    case eyeOff = "eye-off"
    case fileDown = "file-down"
    case filePlus = "file-plus-corner"
    case fileText = "file-text"
    case flask = "flask-conical"
    case folder
    case folderOpen = "folder-open"
    case folderPlus = "folder-plus"
    case gitCompare = "git-compare"
    case history = "rotate-ccw-clock"
    case image
    case keyboard
    case languages
    case link
    case loader = "loader-circle"
    case lock
    case message = "message-square-text"
    case monitorCog = "monitor-cog"
    case network
    case panelLeftClose = "panel-left-close"
    case panelLeftOpen = "panel-left-open"
    case paperclip
    case pencil
    case play
    case plus
    case refresh = "refresh-cw"
    case reset = "rotate-ccw"
    case rocket
    case save
    case search
    case send
    case server
    case settings
    case sliders = "sliders-horizontal"
    case square
    case star
    case starFilled = "star-filled"
    case thumbsDown = "thumbs-down"
    case thumbsUp = "thumbs-up"
    case trash
    case trophy
    case upload
    case variable
    case close = "x"
}

struct IconView: View {
    var icon: Icon
    var size: CGFloat

    init(_ icon: Icon, size: CGFloat = Metrics.iconSize) {
        self.icon = icon
        self.size = size
    }

    var body: some View {
        Image("Icons/\(icon.rawValue)")
            .resizable()
            .renderingMode(.template)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// `Loader2` with `animate-spin`.
struct Spinner: View {
    var size: CGFloat = Metrics.iconSize
    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spinning = false

    var body: some View {
        IconView(.loader, size: size)
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .animation(reduceMotion ? nil : .linear(duration: 1).repeatForever(autoreverses: false), value: spinning)
            .onAppear { spinning = true }
    }
}
