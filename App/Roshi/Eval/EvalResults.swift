import RoshiKit
import SwiftUI

/// The bottom half of the Eval view.
struct EvalResults: View {
    var model: AppModel
    @State private var tab = Tab.results

    private enum Tab: Hashable { case results, compare }

    var body: some View {
        VStack(spacing: 0) {
            PanelHeader(spacing: 4) {
                LineTabs(selection: $tab, options: tabs, accessibilityLabel: L10n.string("eval.results"))
                Spacer(minLength: 0)
                Group {
                    IconButton(icon: .fileDown, tooltip: L10n.string("eval.exportRunJson")) {
                        model.exportCurrentEvalRun(csv: false)
                    }
                    IconButton(icon: .download, tooltip: L10n.string("eval.exportMetricsCsv")) {
                        model.exportCurrentEvalRun(csv: true)
                    }
                }
                .disabled(!model.canExportCurrentEvalRun)
            }
            Group {
                switch tab {
                case .results: ResultsGrid(model: model)
                case .compare: EvalCompareView(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var tabs: [TabOption<Tab>] {
        let compared = model.evalCompareIds.count
        return [
            TabOption(value: .results, title: L10n.string("eval.results")),
            TabOption(
                value: .compare, title: L10n.string("eval.compare"), badge: compared > 0 ? .count(compared) : .none),
        ]
    }
}

private struct ResultsGrid: View {
    var model: AppModel

    private static let spacing: CGFloat = 12
    private static let minCardWidth: CGFloat = 320
    /// The main column's width when the window reaches the web's three-column breakpoint.
    private static let threeColumnWidth: CGFloat = 979

    var body: some View {
        let runners = model.evalRecordRunners
        if runners.isEmpty {
            EmptyState(
                icon: .flask, title: L10n.string("eval.emptyResultsTitle"),
                description: L10n.string("eval.emptyResultsDescription"))
        } else {
            GeometryReader { proxy in
                ScrollArea {
                    LazyVGrid(columns: columns(in: proxy.size.width), spacing: Self.spacing) {
                        ForEach(runners) { runner in
                            ResultCard(
                                model: model, runner: runner,
                                result: model.evalResults[runner.id] ?? EvalRunResult(runnerId: runner.id)
                            )
                            .frame(height: 420)
                        }
                    }
                    .padding(Self.spacing)
                }
            }
        }
    }

    private func columns(in width: CGFloat) -> [GridItem] {
        let fitting = Int((width - Self.spacing) / (Self.minCardWidth + Self.spacing))
        let count = min(max(fitting, 1), width >= Self.threeColumnWidth ? 3 : 2)
        return Array(repeating: GridItem(.flexible(), spacing: Self.spacing), count: count)
    }
}
