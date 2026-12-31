import RoshiKit
import SwiftUI

/// Dims the window and shows a card above it. The caller draws the card contents.
struct ModalOverlay<Card: View>: View {
    var alignment = Alignment.center
    var onDismiss: () -> Void
    @ViewBuilder var card: Card

    var body: some View {
        ZStack(alignment: alignment) {
            Color.black.opacity(0.15)
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)
                .accessibilityHidden(true)
            card.accessibilityAddTraits(.isModal)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

enum DialogMetrics {
    static let width: CGFloat = 384
    static let contentWidth = width - 32
}

/// The web `Dialog`: a 384px card with a title, content, and a tinted footer band.
struct DialogCard<Content: View, Footer: View>: View {
    var title: String
    var description: String?
    /// Alert dialogs have tighter text, no footer band, and no close button.
    var isAlert = false
    var showsClose = true
    var onClose: () -> Void
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: isAlert ? 6 : 8) {
                    Text(title).textStyle(.large.medium.solid, Palette.foreground)
                    if let description {
                        Text(TextStyle.regular.filled(description, width: DialogMetrics.contentWidth))
                            .textStyle(.regular, Palette.mutedForeground)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if Content.self != EmptyView.self { content }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                footer
            }
            .padding([.horizontal, .bottom], 16)
            .padding(.top, isAlert ? 0 : 16)
            .background { if !isAlert { Palette.muted.opacity(0.3) } }
            .overlay(alignment: .top) { if !isAlert { Hairline() } }
        }
        .frame(width: DialogMetrics.width)
        .overlay(alignment: .topTrailing) {
            if showsClose, !isAlert { DialogCloseButton(action: onClose).padding(8) }
        }
        .floatingSurface(Palette.background, radius: Radius.extraLarge)
    }
}

extension DialogCard where Content == EmptyView {
    init(
        title: String, description: String?, isAlert: Bool = false, onClose: @escaping () -> Void,
        @ViewBuilder footer: () -> Footer
    ) {
        self.init(
            title: title, description: description, isAlert: isAlert, onClose: onClose, content: { EmptyView() },
            footer: footer)
    }
}

struct DialogCloseButton: View {
    var action: () -> Void

    var body: some View {
        IconButton(
            icon: .close, tint: Palette.foreground, tooltip: L10n.string("common.close"), action: action)
    }
}

/// A panel that slides over the left edge of the window.
struct SideSheet<Content: View, Footer: View>: View {
    var width: CGFloat
    var title: String
    var description: String
    var onClose: () -> Void
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).textStyle(.regular.medium.tracking(em: -0.025), Palette.foreground)
                Text(description).textStyle(.small, Palette.mutedForeground)
            }
            .padding(.leading, 16)
            .padding(.trailing, 48)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hairlineBelow()
            ScrollArea { content }
            if Footer.self != EmptyView.self {
                HStack(spacing: 8) { footer }.padding(16).hairlineAbove()
            }
        }
        .frame(width: width - 1)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .topTrailing) { DialogCloseButton(action: onClose).padding(8) }
        .background(Palette.sidebar)
        .padding(.trailing, 1)
        .background { Palette.sidebarBorder }
        .background {
            Rectangle().fill(.black).padding(5).shadow(color: .black.opacity(0.1), radius: 12.5, y: 20)
        }
    }
}

/// Destructive confirmation with Cancel and one action.
struct ConfirmDialog: View {
    var title: String
    var message: String
    var confirmTitle: String
    var isAlert = false
    var onCancel: () -> Void
    var onConfirm: () -> Void

    var body: some View {
        DialogCard(title: title, description: message, isAlert: isAlert, onClose: onCancel) {
            Button(L10n.string("common.cancel"), action: onCancel)
                .buttonStyle(ActionButtonStyle(variant: .outline, size: isAlert ? .small : .regular))
                .keyboardShortcut(.cancelAction)
            Button(confirmTitle, action: onConfirm)
                .buttonStyle(ActionButtonStyle(variant: .destructive, size: isAlert ? .small : .regular))
                .keyboardShortcut(.defaultAction)
        }
    }
}
