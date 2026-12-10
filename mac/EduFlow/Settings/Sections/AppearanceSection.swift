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
                Text("Theme mode")
                    .font(UberFont.text(13))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    RadioCard(title: "Light", desc: "Always light design", value: ThemeMode.light.rawValue, selection: themeSelection)
                    RadioCard(title: "Dark", desc: "Always dark design", value: ThemeMode.dark.rawValue, selection: themeSelection)
                    RadioCard(title: "System", desc: "Follows system light/dark", value: ThemeMode.system.rawValue, selection: themeSelection)
                }
                Text("Accent color:")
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
