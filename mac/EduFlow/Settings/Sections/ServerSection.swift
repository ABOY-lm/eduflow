import SwiftUI

/// Settings section: server or demo mode.
struct ServerSection: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(TokenStore.self) private var store
    @Bindable var vm: SettingsViewModel
    /// Rejection message for an obviously invalid server address (#17);
    /// `SettingsViewModel.applyBaseURL` delegates to
    /// `TokenStore.setBaseURL`, which now validates and normalizes.
    @State private var serverURLError: String?

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                (store.isDemo ? Text("Demo-Modus") : Text("Server"))
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                if store.isDemo {
                    Text("Only synthetic sample data is loaded from the local demo server.")
                        .font(UberFont.text(13))
                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                } else {
                    UberTextField(
                        text: $vm.baseURL,
                        placeholder: NSLocalizedString("settings_baseurl_placeholder", value: "Base URL", comment: "Einstellungen: Basis-URL Platzhalter"),
                        icon: "server.rack"
                    )
                    Button(NSLocalizedString("Apply", value: "Apply", comment: "UI-Literal")) { applyServerURL() }
                        .buttonStyle(UberButtonStyle(.smallLight))
                        .hoverLift()
                    if let serverURLError {
                        Text(serverURLError)
                            .font(UberFont.text(12))
                            .foregroundStyle(EduFlowPalette.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .onChange(of: vm.baseURL) { serverURLError = nil }
    }

    /// Applies the typed server address (#17): obviously invalid input
    /// is rejected with a message and never reaches the store; valid
    /// input is normalized by `TokenStore.setBaseURL` via the view model.
    private func applyServerURL() {
        guard TokenStore.validatedBaseURL(vm.baseURL) != nil else {
            serverURLError = TokenStore.invalidServerURLMessage
            return
        }
        serverURLError = nil
        vm.applyBaseURL()
    }
}
