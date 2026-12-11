import SwiftUI

/// Settings section: overview widgets and their order.
struct OverviewSection: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(TokenStore.self) private var store
    @Bindable var vm: SettingsViewModel
    @State private var weatherSearch: WeatherCitySearchController?

    /// Order of the overview sections (belongs here rather than to the
    /// overview itself; saved as `ov_order` when saving).
    private static let overviewOrderLabels = [
        "messages": "Messages",
        "homework": "Homework",
        "weather": "Weather",
    ]
    private static let overviewOrderKeys = ["messages", "homework", "weather"]

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Overview")
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                UberStepper(NSLocalizedString("settings_max_unread_label", value: "Max. unread messages", comment: "Einstellungen: ungelesene Nachrichten"), value: $vm.values.ovUnread, in: 1...50)
                UberStepper(NSLocalizedString("settings_max_homework_label", value: "Max. open homework", comment: "Einstellungen: offene Hausaufgaben"), value: $vm.values.ovHomework, in: 1...50)
                UberToggle(NSLocalizedString("settings_toggle_wetter_map", value: "Show weather map", comment: "Einstellungen: Wetterkarte"), isOn: $vm.values.ovWetter)
                UberTextField(
                    text: weatherCityBinding,
                    placeholder: NSLocalizedString("settings_wetter_city_placeholder", value: "Weather: city (optional)", comment: "Einstellungen: Wetterstadt Platzhalter"),
                    icon: "mappin.and.ellipse"
                )
                weatherCitySuggestions
                Text(NSLocalizedString("settings_ov_order_title", value: "Section order", comment: "Einstellungen: Reihenfolge Titel"))
                    .font(UberFont.text(13, weight: .bold))
                    .tracking(0.8)
                    .textCase(.uppercase)
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                    .padding(.top, 4)
                let order = parsedOverviewOrder()
                ForEach(Array(order.enumerated()), id: \.offset) { index, key in
                    HStack(spacing: 4) {
                        Text(LocalizedStringKey(Self.overviewOrderLabels[key] ?? key))
                            .font(UberFont.text(14, weight: .semibold))
                        Spacer()
                        IconButton(icon: "chevron.up", label: NSLocalizedString("common_move_up", value: "Move up", comment: "Action: move up"), help: NSLocalizedString("Bereich nach oben verschieben", value: "Move section up", comment: "Settings: move section up"), disabled: index == 0) {
                            moveOverviewOrder(from: index, by: -1)
                        }
                        IconButton(icon: "chevron.down", label: NSLocalizedString("common_move_down", value: "Move down", comment: "Action: move down"), help: NSLocalizedString("Bereich nach unten verschieben", value: "Move section down", comment: "Settings: move section down"), disabled: index == order.count - 1) {
                            moveOverviewOrder(from: index, by: 1)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Text(NSLocalizedString("settings_ov_order_hint", value: "Applied when you save.", comment: "Einstellungen: Reihenfolge Hinweis"))
                    .font(UberFont.text(12))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
            }
        }
        .onAppear { ensureWeatherSearchController() }
        .onDisappear { weatherSearch?.cancel() }
        .onChange(of: vm.isSaving) { _, saving in
            if saving { weatherSearch?.cancel() }
        }
    }

    /// Field binding: typing drives the debounced city search. Programmatic
    /// changes (loading values, picking a suggestion) bypass this setter,
    /// so they do not start a search of their own.
    private var weatherCityBinding: Binding<String> {
        Binding(
            get: { vm.values.wetterCity },
            set: { newValue in
                vm.values.wetterCity = newValue
                // No search while saving: save completion replaces the
                // values wholesale, so a search started now would apply
                // results for text the field no longer shows.
                if !vm.isSaving {
                    weatherSearch?.queryChanged(newValue)
                }
            }
        )
    }

    private func ensureWeatherSearchController() {
        guard weatherSearch == nil else { return }
        let store = self.store
        // Session-expiry handling mirrors SettingsViewModel: clear the
        // store, and ContentView's observation of `isLoggedIn` routes to
        // login (its onSessionExpired does the same `selection = .login`,
        // which is not reachable from this section).
        weatherSearch = WeatherCitySearchController(
            client: store.makeClient(),
            isLoggedIn: { store.isLoggedIn },
            onSessionExpired: { store.clear() }
        )
    }

    /// Picking writes the suggestion's query into `wetterCity` directly;
    /// the existing Save flow then persists it as `wetter_city`.
    private func pickWeatherCity(_ suggestion: WetterCitySuggestion) {
        guard let weatherSearch else { return }
        let query = weatherSearch.select(suggestion)
        guard !query.isEmpty else { return }
        vm.values.wetterCity = query
    }

    @ViewBuilder
    private var weatherCitySuggestions: some View {
        if let search = weatherSearch {
            if search.isSearching {
                Text(NSLocalizedString("settings_weather_searching", value: "Searching cities…", comment: "Einstellungen: Wetter-Stadtsuche läuft"))
                    .font(UberFont.text(12))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
            }
            if let errorMessage = search.errorMessage {
                Text(verbatim: errorMessage)
                    .font(UberFont.text(12))
                    .foregroundStyle(EduFlowPalette.red)
            } else if search.searchCompleted && search.suggestions.isEmpty {
                Text(NSLocalizedString("settings_weather_none", value: "No cities found", comment: "Einstellungen: Wetter-Stadtsuche ohne Treffer"))
                    .font(UberFont.text(12))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
            }
            ForEach(Array(search.suggestions.enumerated()), id: \.offset) { _, suggestion in
                Button {
                    pickWeatherCity(suggestion)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: suggestion.displayName)
                            .font(UberFont.text(14, weight: .semibold))
                            .foregroundStyle(EduFlowPalette.ink(scheme))
                        if !suggestion.region.isEmpty {
                            Text(verbatim: suggestion.region)
                                .font(UberFont.text(12))
                                .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(EduFlowPalette.surface1(scheme))
                    .clipShape(.rect(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(EduFlowPalette.border(scheme), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: suggestion.suggestionLabel))
            }
        }
    }

    private func parsedOverviewOrder() -> [String] {
        let parsed = vm.values.ovOrder
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { Self.overviewOrderKeys.contains($0) }
        return parsed + Self.overviewOrderKeys.filter { !parsed.contains($0) }
    }

    private func moveOverviewOrder(from: Int, by offset: Int) {
        let order = parsedOverviewOrder()
        guard order.indices.contains(from) else { return }
        let target = min(max(from + offset, 0), order.count - 1)
        guard target != from else { return }
        var result = order
        let item = result.remove(at: from)
        result.insert(item, at: target)
        vm.values.ovOrder = result.joined(separator: ",")
    }
}
