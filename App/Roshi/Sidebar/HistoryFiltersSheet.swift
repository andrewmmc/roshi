import RoshiKit
import SwiftUI

struct HistoryFiltersSheet: View {
    @Bindable var model: AppModel

    var body: some View {
        SideSheet(
            width: 320, title: L10n.string("history.filtersTitle"),
            description: L10n.string("history.filtersDescription"), onClose: close
        ) {
            VStack(spacing: 18) {
                filter("history.provider", "history.filterByProvider", $model.historyFilters.providerId, providers)
                filter("history.model", "history.filterByModel", $model.historyFilters.modelId, models)
                filter("history.dateRange", "history.filterByDate", $model.historyFilters.dateRange, Self.dates)
                filter(
                    "history.statusCode", "history.filterByStatusCode", $model.historyFilters.statusCodeClass,
                    Self.statusCodes,
                    title: model.historyFilters.statusCodeClass == .all ? L10n.string("history.anyHttp") : nil)
                filter("history.folder", "history.filterByFolder", $model.historyFilters.collectionId, folders)
                filter(
                    "history.savedRequest", "history.filterBySavedRequest", $model.historyFilters.savedRequestId,
                    savedRequests)
            }
            .padding(16)
            .padding(.bottom, 6)
        } footer: {
            Button(L10n.string("history.clearAllFilters")) {
                model.historyFilters = .default
                close()
            }
            .buttonStyle(ActionButtonStyle(variant: .outline, fills: true))
            .disabled(model.historyFilters.isDefault)
        }
    }

    private func close() { model.historyFiltersOpen = false }

    private func filter<Value: Hashable>(
        _ label: String, _ accessibilityLabel: String, _ selection: Binding<Value>,
        _ options: [(value: Value, title: String)], title: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // The web label sits low in a 24px line.
            Text(L10n.string(label)).textStyle(.small.medium, Palette.mutedForeground)
                .padding(.top, 5)
                .padding(.bottom, 3)
            SelectField(
                selection: selection, options: options, title: title,
                accessibilityLabel: L10n.string(accessibilityLabel))
        }
    }

    private var providers: [(value: String, title: String)] {
        [("all", L10n.string("history.allProviders"))]
            + buildHistoryProviderOptions(model.history.entries).map { ($0.id, $0.name) }
    }

    private var models: [(value: String, title: String)] {
        [("all", L10n.string("history.allModels"))]
            + buildHistoryModelOptions(model.history.entries).map { ($0, $0) }
    }

    private var folders: [(value: String, title: String)] {
        [("all", L10n.string("history.allFolders"))] + model.collections.collections.map { ($0.id, $0.name) }
    }

    private var savedRequests: [(value: String, title: String)] {
        [("all", L10n.string("history.allRequests"))] + model.collections.savedRequests.map { ($0.id, $0.name) }
    }

    private static var dates: [(value: HistoryDateRangeFilter, title: String)] {
        [
            (.all, L10n.string("history.dateAnyTime")),
            (.today, L10n.string("history.dateToday")),
            (.last7Days, L10n.string("history.dateLast7Days")),
            (.last30Days, L10n.string("history.dateLast30Days")),
        ]
    }

    private static var statusCodes: [(value: HistoryStatusCodeClassFilter, title: String)] {
        HistoryStatusCodeClassFilter.allCases.map { value in
            switch value {
            case .all: (value, L10n.string("history.anyHttpStatus"))
            case .none: (value, L10n.string("history.noStatus"))
            case .xx2, .xx3, .xx4, .xx5: (value, value.rawValue)
            }
        }
    }
}
