import SwiftUI

/// Settings section: homework default filter.
struct HomeworkSection: View {
    @Environment(\.colorScheme) private var scheme
    @Bindable var vm: SettingsViewModel

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Homework")
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                Text("Default filter")
                    .font(UberFont.text(13, weight: .bold))
                    .tracking(0.8)
                    .textCase(.uppercase)
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    RadioCard(title: NSLocalizedString("homework_filter_all", value: "All", comment: "Einstellungen: Filter alle"), desc: NSLocalizedString("settings_filter_all_desc", value: "Show everything", comment: "Einstellungen: Filter alle Beschreibung"), value: "alle", selection: $vm.values.hwStatus)
                    RadioCard(title: NSLocalizedString("settings_filter_open_title", value: "Only open", comment: "Einstellungen: Filter offene"), desc: NSLocalizedString("settings_filter_open_desc", value: "Without done", comment: "Einstellungen: Filter offene Beschreibung"), value: "offen", selection: $vm.values.hwStatus)
                    RadioCard(title: NSLocalizedString("settings_filter_overdue_title", value: "Only past due", comment: "Einstellungen: Filter überfällige"), desc: NSLocalizedString("settings_filter_overdue_desc", value: "Past due", comment: "Einstellungen: Filter überfällige Beschreibung"), value: "überfällig", selection: $vm.values.hwStatus)
                    RadioCard(title: NSLocalizedString("settings_filter_done_title", value: "Only completed", comment: "Einstellungen: Filter erledigte"), desc: NSLocalizedString("settings_filter_done_desc", value: "Completed tasks", comment: "Einstellungen: Filter erledigte Beschreibung"), value: "erledigt", selection: $vm.values.hwStatus)
                    RadioCard(title: NSLocalizedString("homework_filter_trash", value: "Recycle bin", comment: "Einstellungen: Filter Papierkorb"), desc: NSLocalizedString("settings_filter_trash_desc", value: "Hidden", comment: "Einstellungen: Filter Papierkorb Beschreibung"), value: "papierkorb", selection: $vm.values.hwStatus)
                }
                UberToggle(NSLocalizedString("settings_toggle_hw_tests", value: "Include tests and exams", comment: "Einstellungen: Tests einbeziehen"), isOn: $vm.values.hwTests)
            }
        }
    }
}
