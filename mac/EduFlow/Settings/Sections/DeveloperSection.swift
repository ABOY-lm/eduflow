import SwiftUI

/// Settings section: developer options and onboarding reset.
struct DeveloperSection: View {
    @Environment(\.colorScheme) private var scheme
    @Bindable var vm: SettingsViewModel
    @AppStorage("de.eduflow.developerOptionsEnabledV1") private var developerOptionsEnabled = false
    let onLogout: () -> Void

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Developer options")
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                UberToggle(NSLocalizedString("settings_toggle_dev_options", value: "Enable developer options", comment: "Einstellungen: Entwickleroptionen"), isOn: $developerOptionsEnabled)

                if developerOptionsEnabled {
                    Text("Signs you out and restarts the introduction.")
                        .font(UberFont.text(12))
                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                    Button(vm.isLoggingOut ? NSLocalizedString("Signing out …", value: "Signing out …", comment: "UI-Literal") : NSLocalizedString("Run onboarding again", value: "Run onboarding again", comment: "UI-Literal")) {
                        guard !vm.isLoggingOut else { return }
                        OnboardingState.reset()
                        Task {
                            await vm.logout()
                            onLogout()
                        }
                    }
                    .buttonStyle(UberButtonStyle(.smallLight))
                    .hoverLift()
                    .disabled(vm.isLoggingOut)
                    .foregroundStyle(EduFlowPalette.red)
                }
            }
        }
    }
}
