import SwiftUI

/// Settings section: navigation bar (visible sections and their order).
struct NavigationSection: View {
    @Environment(\.colorScheme) private var scheme
    @State private var topBarOrder: [TopBarSection] = TopBarConfig.visible

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(NSLocalizedString("settings_navbar_title", value: "Navigation bar", comment: "Einstellungen: Navigationsleiste Titel"))
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                Text(NSLocalizedString("settings_navbar_desc", value: "Choose which sections appear on top and in which order. Events stay reachable via the profile menu even without a tab.", comment: "Einstellungen: Navigationsleiste Beschreibung"))
                    .font(UberFont.text(13))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                ForEach(Array(topBarOrder.enumerated()), id: \.element.id) { index, section in
                    HStack(spacing: 4) {
                        Text(LocalizedStringKey(section.title))
                            .font(UberFont.text(14, weight: .semibold))
                        Spacer()
                        IconButton(icon: "chevron.up", label: NSLocalizedString("common_move_up", value: "Move up", comment: "Action: move up"), help: NSLocalizedString("Bereich nach oben verschieben", value: "Move section up", comment: "Settings: move section up"), disabled: index == 0) {
                            topBarOrder = TopBarConfig.move(topBarOrder, from: index, by: -1)
                            TopBarConfig.save(topBarOrder)
                        }
                        IconButton(icon: "chevron.down", label: NSLocalizedString("common_move_down", value: "Move down", comment: "Action: move down"), help: NSLocalizedString("Bereich nach unten verschieben", value: "Move section down", comment: "Settings: move section down"), disabled: index == topBarOrder.count - 1) {
                            topBarOrder = TopBarConfig.move(topBarOrder, from: index, by: 1)
                            TopBarConfig.save(topBarOrder)
                        }
                        IconButton(icon: "minus", label: "Remove", help: NSLocalizedString("Bereich aus der Leiste entfernen", value: "Remove section from the bar", comment: "Settings: remove section from the bar")) {
                            topBarOrder = topBarOrder.filter { $0 != section }
                            TopBarConfig.save(topBarOrder)
                        }
                    }
                    .padding(.vertical, 4)
                }
                let hidden = TopBarSection.allCases.filter { !topBarOrder.contains($0) }
                if !hidden.isEmpty {
                    Text(NSLocalizedString("settings_navbar_available", value: "Available", comment: "Einstellungen: verfügbare Bereiche"))
                        .font(UberFont.text(13, weight: .bold))
                        .tracking(0.8)
                        .textCase(.uppercase)
                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                        .padding(.top, 4)
                    ForEach(hidden) { section in
                        HStack(spacing: 4) {
                            Text(LocalizedStringKey(section.title))
                                .font(UberFont.text(14, weight: .semibold))
                                .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                            Spacer()
                            IconButton(icon: "plus", label: NSLocalizedString("Hinzufügen", value: "Add", comment: "Settings: add section"), help: NSLocalizedString("Bereich zur Leiste hinzufügen", value: "Add section to the bar", comment: "Settings: add section to the bar")) {
                                topBarOrder = topBarOrder + [section]
                                TopBarConfig.save(topBarOrder)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }
}
