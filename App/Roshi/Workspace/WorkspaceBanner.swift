import RoshiKit
import SwiftUI

/// The strip above the whole workspace: request warnings first, then the setup checklist.
struct WorkspaceBanner: View {
    var model: AppModel

    var body: some View {
        let warnings = model.compatibilityPreviewWarnings
        if warnings.isEmpty {
            FirstRunChecklist(model: model)
        } else {
            CompatibilityWarning(warnings: warnings)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .hairlineBelow(Palette.border.opacity(0.7))
        }
    }
}

private struct CompatibilityWarning: View {
    var warnings: [String]

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            IconView(.alertTriangle).foregroundStyle(Palette.warning).padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.string("request.settingsOmitted")).textStyle(.small.medium)
                ForEach(warnings, id: \.self) { warning in
                    HStack(alignment: .top, spacing: 0) {
                        Text("•").textStyle(.small).frame(width: 16)
                        Text(warning).textStyle(.small)
                    }
                }
            }
        }
        .foregroundStyle(Palette.warningBannerText)
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Palette.warningTint.opacity(0.1), border: Palette.warningTint.opacity(0.25))
        .accessibilityElement(children: .combine)
    }
}

private struct FirstRunChecklist: View {
    var model: AppModel

    private struct Step: Identifiable {
        var id: String
        var action: String
        var isComplete = false
        var perform: () -> Void
    }

    var body: some View {
        let isIncomplete = isFirstRunSetupIncomplete(model.providers.providers)
        if isIncomplete || model.ui.checklistOpen {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.string("onboarding.title")).textStyle(.body.medium, Palette.foreground)
                    Text(L10n.string("onboarding.subtitle")).textStyle(.body, Palette.mutedForeground)
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
                VStack(spacing: 6) { ForEach(steps) { row($0) } }
                    .frame(minWidth: 280, maxWidth: 576)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(Palette.muted.opacity(0.2))
            .overlay(alignment: .topTrailing) {
                if !isIncomplete {
                    PlainIconButton(
                        icon: .close, hoverTint: Palette.mutedForeground,
                        label: L10n.string("onboarding.closeChecklist")
                    ) { model.ui.checklistOpen = false }
                    .padding(6)
                }
            }
            .hairlineBelow(Palette.border.opacity(0.7))
        }
    }

    private var steps: [Step] {
        let providers = model.providers.providers
        let setupProvider = model.providers.selectedProviderId ?? providers.first?.id
        let hasKey = hasConfiguredApiKey(providers)
        let hasModel = hasPickedModel(providers)
        var steps = [
            Step(id: "onboarding.stepApiKey", action: "onboarding.actionAddApiKey", isComplete: hasKey) {
                model.ui.openProviderSettings(providerId: setupProvider, focusApiKey: true)
            },
            Step(id: "onboarding.stepModel", action: "onboarding.actionBrowseModels", isComplete: hasModel) {
                model.ui.openModelMarket(providerId: setupProvider)
            },
        ]
        if hasKey, hasModel {
            steps.append(
                Step(id: "onboarding.stepSend", action: "onboarding.actionInsertSample") { model.insertSamplePrompt() })
        }
        return steps
    }

    private func row(_ step: Step) -> some View {
        HStack(spacing: 8) {
            IconView(step.isComplete ? .checkCircle : .circle)
                .foregroundStyle(step.isComplete ? Palette.success : Palette.mutedForeground.opacity(0.5))
            Text(L10n.string(step.id))
                .strikethrough(step.isComplete)
                .textStyle(.body, step.isComplete ? Palette.mutedForeground : Palette.foreground)
                .lineLimit(1)
            Spacer(minLength: 0)
            if !step.isComplete {
                Button(L10n.string(step.action), action: step.perform)
                    .buttonStyle(ActionButtonStyle(variant: .outline, size: .extraSmall))
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
    }
}
