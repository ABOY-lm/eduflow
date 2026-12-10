import SwiftUI

/// Settings section: clock format.
struct TimeFormatSection: View {
    @Bindable var vm: SettingsViewModel

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(NSLocalizedString("settings_time_title", value: "Clock format", comment: "Einstellungen: Uhrzeitformat Titel"))
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    RadioCard(title: NSLocalizedString("settings_time_24", value: "24-hour", comment: "Einstellungen: 24 Stunden"), desc: NSLocalizedString("settings_time_24_desc", value: "e.g. 14:05", comment: "Einstellungen: 24 Stunden Beispiel"), value: "24h", selection: $vm.values.timeFormat)
                    RadioCard(title: NSLocalizedString("settings_time_12", value: "12-hour", comment: "Einstellungen: 12 Stunden"), desc: NSLocalizedString("settings_time_12_desc", value: "e.g. 2:05 PM", comment: "Einstellungen: 12 Stunden Beispiel"), value: "12h", selection: $vm.values.timeFormat)
                }
            }
        }
    }
}
