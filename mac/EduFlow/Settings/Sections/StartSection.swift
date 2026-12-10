import SwiftUI

/// Settings section: start page after sign-in.
struct StartSection: View {
    @Bindable var vm: SettingsViewModel

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Start page after sign-in")
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    RadioCard(title: NSLocalizedString("Overview", value: "Overview", comment: "Einstellungen: Startseite Übersicht"), desc: NSLocalizedString("settings_landing_overview_desc", value: "Clock, messages, weather", comment: "Einstellungen: Startseite Übersicht Beschreibung"), value: "uebersicht", selection: $vm.values.landing)
                    RadioCard(title: NSLocalizedString("messages_nav_list", value: "Messages", comment: "Einstellungen: Startseite Nachrichten"), desc: NSLocalizedString("settings_landing_messages_desc", value: "Go straight to messages", comment: "Einstellungen: Startseite Nachrichten Beschreibung"), value: "dashboard", selection: $vm.values.landing)
                    RadioCard(title: NSLocalizedString("Homework", value: "Homework", comment: "Einstellungen: Startseite Aufgaben"), desc: NSLocalizedString("settings_landing_homework_desc", value: "Go straight to homework", comment: "Einstellungen: Startseite Aufgaben Beschreibung"), value: "hausaufgaben", selection: $vm.values.landing)
                    RadioCard(title: NSLocalizedString("grades_nav", value: "Grades", comment: "Einstellungen: Startseite Noten"), desc: NSLocalizedString("settings_landing_grades_desc", value: "Go straight to grades", comment: "Einstellungen: Startseite Noten Beschreibung"), value: "noten", selection: $vm.values.landing)
                    RadioCard(title: NSLocalizedString("Timetable", value: "Timetable", comment: "Einstellungen: Startseite Stundenplan"), desc: NSLocalizedString("settings_landing_timetable_desc", value: "Go straight to timetable", comment: "Einstellungen: Startseite Stundenplan Beschreibung"), value: "stundenplan", selection: $vm.values.landing)
                }
            }
        }
    }
}
