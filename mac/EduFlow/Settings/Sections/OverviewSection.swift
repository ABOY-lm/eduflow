import SwiftUI

/// Settings section: overview widgets and their order.
struct OverviewSection: View {
    @Environment(\.colorScheme) private var scheme
    @Bindable var vm: SettingsViewModel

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
                    text: $vm.values.wetterCity,
                    placeholder: NSLocalizedString("settings_wetter_city_placeholder", value: "Weather: city (optional)", comment: "Einstellungen: Wetterstadt Platzhalter"),
                    icon: "mappin.and.ellipse"
                )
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
                        IconButton(icon: "chevron.up", label: "Move up", help: "Move section up", disabled: index == 0) {
                            moveOverviewOrder(from: index, by: -1)
                        }
                        IconButton(icon: "chevron.down", label: "Move down", help: "Move section down", disabled: index == order.count - 1) {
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
