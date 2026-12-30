import RoshiKit
import SwiftUI

struct ToastStack: View {
    var store: ToastStore

    var body: some View {
        VStack(spacing: 8) {
            ForEach(store.toasts) { toast in
                Text(toast.message)
                    .textStyle(.body.medium, Palette.background)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Palette.foreground, in: RoundedRectangle(cornerRadius: Radius.large))
                    .shadow(color: .black.opacity(0.1), radius: 7.5, y: 10)
                    .transition(.opacity.combined(with: .offset(y: 8)))
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(toast.duration))
                        store.remove(toast.id)
                    }
            }
        }
        .padding(.bottom, 16)
        .animation(.easeOut(duration: 0.15), value: store.toasts.map(\.id))
        .allowsHitTesting(false)
    }
}
