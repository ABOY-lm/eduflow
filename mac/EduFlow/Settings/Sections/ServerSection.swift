import SwiftUI

/// Settings section: server or demo mode.
struct ServerSection: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(TokenStore.self) private var store
    @Bindable var vm: SettingsViewModel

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
                    Button(NSLocalizedString("Apply", value: "Apply", comment: "UI-Literal")) { vm.applyBaseURL() }
                        .buttonStyle(UberButtonStyle(.smallLight))
                        .hoverLift()
                }
            }
        }
    }
}
