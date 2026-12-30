import RoshiKit
import SwiftUI

/// Runs one prompt against several models and compares the results.
struct EvalView: View {
    var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            EvalToolbar(model: model)
            if let error = model.evalError {
                Text(error)
                    .textStyle(.small, Palette.destructive)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(Palette.destructive.opacity(0.1))
                    .hairlineBelow(Palette.destructive.opacity(0.4))
            }
            StackedSplitView(
                storageKey: "eval-split", defaultFraction: 0.45, minTopFraction: 0.22, minBottomFraction: 0.25
            ) {
                EvalSetup(model: model)
            } bottom: {
                EvalResults(model: model)
            }
        }
        .background(Palette.background)
    }
}

private struct EvalToolbar: View {
    @Bindable var model: AppModel
    @State private var width: CGFloat = 0

    var body: some View {
        Group {
            if width > 0, width < Metrics.toolbarCompactWidth { compact } else { regular }
        }
        .readingFrame { width = $0.width }
    }

    private var regular: some View {
        PanelHeader {
            OpenSidebarButton(model: model)
            ViewToggle(selection: $model.ui.mainView)
            environment
            EnvironmentPreviewButton(model: model)
            Spacer(minLength: 0)
            judgingLabel
            runButton
        }
    }

    private var compact: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                OpenSidebarButton(model: model)
                ViewToggle(selection: $model.ui.mainView)
                Spacer(minLength: 0)
                judgingLabel
                IconMenu(label: L10n.string("request.moreActions")) {
                    MenuItem(L10n.string("request.envPreview"), icon: .eye) { model.environmentPreviewOpen = true }
                }
                runButton
            }
            environment
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .hairlineBelow(Palette.border.opacity(0.7))
    }

    private var environment: some View {
        EnvironmentSelect(model: model).frame(maxWidth: 150).fixedSize()
    }

    @ViewBuilder
    private var judgingLabel: some View {
        if model.evalJudging { Text(L10n.string("eval.judging")).textStyle(.small, Palette.mutedForeground) }
    }

    @ViewBuilder
    private var runButton: some View {
        if model.isEvalBusy {
            Button(action: model.cancelEval) {
                ActionLabel(L10n.string("eval.stopAll"), icon: .square, shortcut: "Esc")
            }
            .buttonStyle(ActionButtonStyle(variant: .destructive, size: .small))
        } else {
            Button(action: model.runEval) {
                ActionLabel(L10n.string("eval.runEval"), icon: .play, shortcut: "⌘↵")
            }
            .buttonStyle(ActionButtonStyle(size: .small))
            .disabled(!model.canRunEval)
            .help(model.evalRunners.isEmpty ? L10n.string("eval.addRunnerHint") : "")
        }
    }
}
