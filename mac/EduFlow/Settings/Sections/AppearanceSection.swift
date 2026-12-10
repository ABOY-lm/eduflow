import SwiftUI

/// Settings section: appearance and accent color.
struct AppearanceSection: View {
    @Environment(\.colorScheme) private var scheme
    @State private var accent = Accent.stored

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Appearance")
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                Text("Light and dark follow the system. Accent color:")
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
