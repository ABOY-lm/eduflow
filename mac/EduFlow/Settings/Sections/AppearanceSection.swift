import SwiftUI

/// Settings section: appearance and accent color.
struct AppearanceSection: View {
    @Environment(\.colorScheme) private var scheme
    @State private var accent = Accent.stored
    @State private var themeMode = ThemeMode.stored

    /// RadioCard works on String selections; adapt it to ThemeMode.
    private var themeSelection: Binding<String> {
        Binding(
            get: { themeMode.rawValue },
            set: { newValue in
                themeMode = ThemeMode.resolve(raw: newValue)
                ThemeMode.stored = themeMode
            }
        )
    }

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Appearance")
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                Text(NSLocalizedString("settings_theme_mode", value: "Theme mode", comment: "Settings: theme mode"))
                    .font(UberFont.text(13))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    RadioCard(title: NSLocalizedString("settings_theme_light", value: "Light", comment: "Settings: theme light"), desc: NSLocalizedString("settings_theme_light_desc", value: "Always light design", comment: "Settings: theme light description"), value: ThemeMode.light.rawValue, selection: themeSelection)
                    RadioCard(title: NSLocalizedString("settings_theme_dark", value: "Dark", comment: "Settings: theme dark"), desc: NSLocalizedString("settings_theme_dark_desc", value: "Always dark design", comment: "Settings: theme dark description"), value: ThemeMode.dark.rawValue, selection: themeSelection)
                    RadioCard(title: NSLocalizedString("System", value: "System", comment: "Settings: theme system"), desc: NSLocalizedString("settings_theme_system_desc", value: "Follows system light/dark", comment: "Settings: theme system description"), value: ThemeMode.system.rawValue, selection: themeSelection)
                }
                Text(NSLocalizedString("settings_accent_color", value: "Accent color:", comment: "Settings: accent color"))
                    .font(UberFont.text(13))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                HStack(spacing: 12) {
                    ForEach(Accent.allCases) { option in
                        Button {
                            accent = option
                            Accent.stored = option
                        } label: {
                            Circle()
                                .fill(option == .black ? EduFlowPalette.ink(scheme) : option.color)
                                .frame(width: 26, height: 26)
                                .overlay {
                                    Circle().stroke(EduFlowPalette.borderStrong(scheme), lineWidth: 1)
                                }
                                .overlay {
                                    if accent == option {
                                        Circle()
                                            .stroke(EduFlowPalette.ink(scheme), lineWidth: 2)
                                            .padding(-4)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .hoverLift()
                        .help(option.displayName)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}
