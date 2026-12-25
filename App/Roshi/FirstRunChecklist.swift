import RoshiKit
import SwiftUI

struct FirstRunChecklist: View {
    @Bindable var model: AppModel
    @SwiftUI.Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let setupIncomplete = isFirstRunSetupIncomplete(model.providers.providers)
        if setupIncomplete || model.ui.checklistOpen {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.string("onboarding.title")).font(.system(size: 13, weight: .medium))
                        Text(L10n.string("onboarding.subtitle")).font(.system(size: 13)).roshiMuted()
                    }
                    Spacer()
                    if model.ui.checklistOpen && !setupIncomplete {
                        Button {
                            model.ui.checklistOpen = false
                        } label: {
                            Image(systemName: "xmark")
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.string("onboarding.closeChecklist"))
                    }
                }
                step(
                    done: hasConfiguredApiKey(model.providers.providers),
                    label: L10n.string("onboarding.stepApiKey"),
                    action: L10n.string("onboarding.actionAddApiKey")
                ) {
                    model.ui.openProviderSettings(
                        providerId: model.providers.selectedProviderId ?? model.providers.providers.first?.id,
                        focusApiKey: true)
                }
                step(
                    done: hasPickedModel(model.providers.providers),
                    label: L10n.string("onboarding.stepModel"),
                    action: L10n.string("onboarding.actionBrowseModels")
                ) {
                    model.ui.openModelMarket(
                        providerId: model.providers.selectedProviderId ?? model.providers.providers.first?.id)
                }
                if hasConfiguredApiKey(model.providers.providers), hasPickedModel(model.providers.providers) {
                    step(
                        done: false, label: L10n.string("onboarding.stepSend"),
                        action: L10n.string("onboarding.actionInsertSample")
                    ) {
                        model.insertSamplePrompt()
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            RoshiHairline()
        }
    }

    private func step(done: Bool, label: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? RoshiTheme.success(colorScheme) : RoshiTheme.mutedForeground(colorScheme))
            Text(label)
                .strikethrough(done)
                .foregroundStyle(done ? RoshiTheme.mutedForeground(colorScheme) : RoshiTheme.foreground(colorScheme))
            Spacer()
            if !done {
                Button(action, action: perform)
                    .buttonStyle(RoshiQuietButtonStyle())
            }
        }
    }
}
