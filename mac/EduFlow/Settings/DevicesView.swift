import CryptoKit
import SwiftUI

/// Markierung der eigenen Sitzung in der Geräte-Liste (reine Logik).
///
/// Server-Wahrheit (`apps/api/src/auth/auth.service.ts`, `devices`):
/// Der Fake-Anbieter schickt `current: true` für die eigene Sitzung; der
/// echte (opaque) Anbieter tut das nicht. In beiden Fällen ist
/// `DeviceInfo.id` aber der SHA-256-Hash des Zugriffs-Tokens
/// (`accessTokenHash`), und der Client kennt sein eigenes Token aus dem
/// `TokenStore`. Der Hash-Abgleich ist daher eine exakte Zuordnung über
/// dieselbe Zeile, die der Server auch zum Widerrufen nutzt — keine
/// Namens- oder User-Agent-Heuristik.
public enum DevicesCurrentMarker {
    /// SHA-256-Hex (UTF-8) wie serverseitig (`hashToken` bzw. `sha256(...)`).
    public static func tokenHash(_ token: String) -> String {
        SHA256.hash(data: Data(token.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    /// Gehört `device` zur laufenden Sitzung? Das Server-Flag gilt, wenn
    /// gesetzt; sonst zählt der Hash-Abgleich mit dem eigenen Token.
    public static func isCurrent(_ device: DeviceInfo, token: String) -> Bool {
        if device.current == true { return true }
        guard !token.isEmpty, !device.id.isEmpty else { return false }
        return tokenHash(token).lowercased() == device.id.lowercased()
    }

    /// ID der eigenen Sitzung oder `nil`, wenn sie nicht bestimmt werden kann.
    public static func currentID(in devices: [DeviceInfo], token: String) -> String? {
        devices.first { isCurrent($0, token: token) }?.id
    }

    /// Hinweistext nötig? Nur bei nicht-leerer Liste ohne bestimmte Sitzung
    /// (leere Liste oder bestimmter Treffer brauchen keine Erklärung).
    public static func showsUndeterminedNotice(in devices: [DeviceInfo], token: String) -> Bool {
        !devices.isEmpty && currentID(in: devices, token: token) == nil
    }
}

/// Geräte-Ansicht (Paket A): eigene Sitzungen ohne Secrets als
/// Datei-Zeilen (`.modal-file`), gezielt widerrufen.
public struct DevicesView: View {
    @Environment(\.colorScheme) private var scheme
    @State private var vm: DevicesViewModel
    /// Ein Neulade-Lauf zur Zeit (Knopf, Ziehgeste und ⌘R teilen ihn).
    @State private var refresh = RefreshGate()
    private let store: TokenStore
    private let onSessionExpired: () -> Void

    public init(store: TokenStore, onSessionExpired: @escaping () -> Void) {
        _vm = State(initialValue: DevicesViewModel(store: store))
        self.store = store
        self.onSessionExpired = onSessionExpired
    }

    /// Eigene Sitzung aus der Liste (siehe `DevicesCurrentMarker`) —
    /// das Token selbst bleibt im Store und erscheint nie in der UI.
    private var currentDeviceID: String? {
        DevicesCurrentMarker.currentID(in: vm.devices, token: store.token)
    }

    private var showsUndeterminedNotice: Bool {
        DevicesCurrentMarker.showsUndeterminedNotice(in: vm.devices, token: store.token)
    }

    public var body: some View {
        ScrollView {
            ScrollOffsetSentinel()
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    PageHead(
                        "Devices",
                        stats: vm.devices.isEmpty ? nil : String(format: NSLocalizedString("devices_count", value: "%d sessions", comment: "Geräte: Sitzungszahl"), vm.devices.count)
                    )
                    refreshButton
                        .padding(.top, 8)
                }
                if vm.isLoading && vm.devices.isEmpty {
                    ProgressView()
                        .controlSize(.large)
                        .frame(maxWidth: .infinity)
                        .padding(48)
                } else if let error = vm.error, vm.devices.isEmpty {
                    ErrorView(message: error.message) {
                        Task { await vm.load(onSessionExpired: onSessionExpired) }
                    }
                } else if vm.devices.isEmpty {
                    Text("No other sessions.")
                        .font(UberFont.text(15))
                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                        .frame(maxWidth: .infinity)
                        .padding(48)
                } else {
                    if let error = vm.error {
                        Notice(error.message)
                    }
                    if showsUndeterminedNotice {
                        Text(NSLocalizedString("devices_current_unknown", value: "This device cannot be determined from the server data, so no session is marked.", comment: "Geräte: eigene Sitzung nicht bestimmbar"))
                            .font(UberFont.text(12))
                            .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(spacing: 8) {
                        ForEach(Array(vm.devices.enumerated()), id: \.element.id) { index, device in
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 8) {
                                        (device.device.isEmpty ? Text("Unknown device") : Text(verbatim: device.device))
                                            .font(UberFont.text(14, weight: .bold))
                                        if let currentDeviceID, device.id == currentDeviceID {
                                            Tag(
                                                NSLocalizedString("devices_current", value: "This device", comment: "Geräte: eigene Sitzung"),
                                                style: .blue
                                            )
                                        }
                                    }
                                    Text(verbatim: "\(device.short) · \(device.created)")
                                        .font(UberFont.text(12))
                                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                                    Text(String(format: NSLocalizedString("devices_valid_until", value: "Valid until %@", comment: "Geräte: Gültigkeit"), device.expires))
                                        .font(UberFont.text(12))
                                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                                }
                                Spacer()
                                Button(NSLocalizedString("Remove", value: "Remove", comment: "UI-Literal")) {
                                    Task { await vm.revoke(device, onSessionExpired: onSessionExpired) }
                                }
                                .buttonStyle(UberButtonStyle(.smallLight))
                                .hoverLift()
                            }
                            .padding(.vertical, 10)
                            .padding(.horizontal, 14)
                            .background(EduFlowPalette.card(scheme))
                            .clipShape(.rect(cornerRadius: 12))
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(EduFlowPalette.border(scheme), lineWidth: 1)
                            }
                            .riseIn(delay: Double(min(index, 8)) * 0.06)
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity)
        }
        .background(EduFlowPalette.canvas(scheme))
        .navigationTitle(NSLocalizedString("settings_devices_nav", value: "Devices", comment: "Geräte: Titel"))
        .task { await vm.load(onSessionExpired: onSessionExpired) }
        .refreshable { await refreshNow() }
        .onRefreshCommand { requestRefresh() }
    }

    // MARK: - Neuladen (Knopf wie auf den anderen Seiten, plus ⌘R)

    /// Derselbe Knopf wie auf Nachrichten und Schule: Symbol, Tooltip und
    /// Sperre während des Ladens.
    private var refreshButton: some View {
        IconButton(
            icon: "arrow.clockwise",
            label: NSLocalizedString("common_refresh", value: "Refresh", comment: "Aktion: neu laden"),
            disabled: refresh.isRunning || vm.isLoading
        ) {
            requestRefresh()
        }
    }

    /// Knopf, Ziehgeste und ⌘R landen hier.
    @MainActor
    private func requestRefresh() {
        Task { await refreshNow() }
    }

    /// Genau eine Anfrage gleichzeitig; das Laden selbst bleibt das
    /// bisherige `load` (frischer Netzweg, Cache nur als Rückfall).
    @MainActor
    private func refreshNow() async {
        guard !vm.isLoading else { return }
        await refresh.run {
            await vm.load(onSessionExpired: onSessionExpired)
        }
    }
}
