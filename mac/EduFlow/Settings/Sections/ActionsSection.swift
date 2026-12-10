import SwiftUI

/// Settings section: save, reload, cache, devices and sign out.
struct ActionsSection: View {
    @Environment(\.colorScheme) private var scheme
    @Bindable var vm: SettingsViewModel
    let onSessionExpired: () -> Void
    let onDevices: () -> Void
    let onLogout: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            PillButton(vm.isSaving ? NSLocalizedString("Saving …", value: "Saving …", comment: "Einstellungen: Speichern läuft") : NSLocalizedString("Save", value: "Save", comment: "Einstellungen: Speichern")) {
                Task { await vm.save(onSessionExpired: onSessionExpired) }
            }
            .disabled(vm.isSaving || vm.isLoading)
            HStack(spacing: 10) {
                Button(NSLocalizedString("Reload", value: "Reload", comment: "UI-Literal")) {
                    Task { await vm.load(onSessionExpired: onSessionExpired) }
                }
                .buttonStyle(UberButtonStyle(.smallLight))
                .hoverLift()
                .disabled(vm.isLoading)
                Button(vm.isClearing ? NSLocalizedString("settings_cache_clear_busy", value: "Clearing cache …", comment: "Einstellungen: Cache leeren läuft") : NSLocalizedString("settings_cache_clear", value: "Clear cache", comment: "Einstellungen: Cache leeren")) {
                    Task { await vm.clearCache(onSessionExpired: onSessionExpired) }
                }
                .buttonStyle(UberButtonStyle(.smallLight))
                .hoverLift()
                .disabled(vm.isClearing)
                Button(NSLocalizedString("Manage devices", value: "Manage devices", comment: "UI-Literal"), action: onDevices)
                    .buttonStyle(UberButtonStyle(.smallLight))
                    .hoverLift()
            }
            Text(vm.localCacheSummary)
                .font(UberFont.text(12))
                .foregroundStyle(EduFlowPalette.inkMuted(scheme))
            Button(vm.isLoggingOut ? NSLocalizedString("Signing out …", value: "Signing out …", comment: "Einstellungen: Abmelden läuft") : NSLocalizedString("Sign out", value: "Sign out", comment: "Einstellungen: Abmelden")) {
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
        .onAppear { vm.refreshLocalCacheInfo() }
    }
}
