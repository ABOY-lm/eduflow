import AppKit
import SwiftUI

/// Settings section: local notifications (issue #10).
///
/// Three toggles — messages, homework, grades — stored on the
/// `TokenStore` under `de.eduflow.notifications.prefs.*` (default on).
/// Turning a category on asks macOS for permission the first time
/// (`notDetermined` only); when permission was denied, the section
/// explains that and offers System Settings, where only the user can
/// re-enable notifications. The scheduler itself is started and
/// stopped from `ContentView` based on login state and these toggles.
struct NotificationsSection: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    let store: TokenStore
    private let deliverer: NotificationDelivering
    @State private var authorization: NotificationAuthorization = .notDetermined
    @State private var isRequestingAuthorization = false

    init(store: TokenStore, deliverer: NotificationDelivering = SystemNotificationDeliverer()) {
        self.store = store
        self.deliverer = deliverer
    }

    var body: some View {
        UberCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(NSLocalizedString("settings_notif_title", value: "Notifications", comment: "Settings: notifications title"))
                    .font(UberFont.text(19, weight: .heavy))
                    .tracking(-0.4)
                Text(NSLocalizedString("settings_notif_desc", value: "EduFlow checks for new entries in the background and shows a local notification.", comment: "Settings: notifications description"))
                    .font(UberFont.text(13))
                    .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                VStack(spacing: 10) {
                    UberToggle(
                        NSLocalizedString("settings_notif_messages", value: "Messages", comment: "Einstellungen: Hinweis neue Nachrichten"),
                        isOn: categoryBinding(
                            isEnabled: { store.notificationMessagesEnabled },
                            setEnabled: store.setNotificationMessagesEnabled
                        )
                    )
                    UberToggle(
                        NSLocalizedString("settings_notif_homework", value: "Homework", comment: "Einstellungen: Hinweis neue Hausaufgaben"),
                        isOn: categoryBinding(
                            isEnabled: { store.notificationHomeworkEnabled },
                            setEnabled: store.setNotificationHomeworkEnabled
                        )
                    )
                    UberToggle(
                        NSLocalizedString("settings_notif_grades", value: "Grades", comment: "Einstellungen: Hinweis neue Noten"),
                        isOn: categoryBinding(
                            isEnabled: { store.notificationGradesEnabled },
                            setEnabled: store.setNotificationGradesEnabled
                        )
                    )
                }
                .disabled(isRequestingAuthorization)

                if authorization == .denied, store.notificationsEnabled {
                    Notice(NSLocalizedString(
                        "settings_notif_denied",
                        value: "Notifications are denied in System Settings, so EduFlow cannot show them. Allow notifications for EduFlow there to turn them back on.",
                        comment: "Einstellungen: Hinweise verweigert"
                    ))
                    PillButton(
                        NSLocalizedString("settings_notif_open_system_settings", value: "Open System Settings", comment: "Einstellungen: Systemeinstellungen öffnen"),
                        style: .smallLight
                    ) {
                        NSWorkspace.shared.open(NotificationSystemSettings.notificationsURL)
                    }
                } else if authorization == .notDetermined, store.notificationsEnabled {
                    Text(NSLocalizedString("settings_notif_permission_hint", value: "macOS asks for permission the first time you turn a category on.", comment: "Settings: notification permission hint"))
                        .font(UberFont.text(12))
                        .foregroundStyle(EduFlowPalette.inkMuted(scheme))
                }
            }
        }
        .task { await refreshAuthorization() }
        .onChange(of: scenePhase) { _, phase in
            // Returning from System Settings: re-read the status so a
            // freshly granted (or revoked) permission clears or shows
            // the denied notice without leaving Settings.
            if phase == .active {
                Task { await refreshAuthorization() }
            }
        }
    }

    /// Toggle binding that also kicks off the (one-time) permission
    /// request when a category is switched on.
    private func categoryBinding(
        isEnabled: @escaping () -> Bool,
        setEnabled: @escaping (Bool) -> Void
    ) -> Binding<Bool> {
        Binding(
            get: isEnabled,
            set: { newValue in
                setEnabled(newValue)
                if newValue {
                    Task { await ensureAuthorization() }
                }
            }
        )
    }

    private func refreshAuthorization() async {
        authorization = await deliverer.authorizationStatus()
    }

    private func ensureAuthorization() async {
        guard !isRequestingAuthorization else { return }
        isRequestingAuthorization = true
        defer { isRequestingAuthorization = false }
        authorization = await NotificationPermissionFlow.ensureAuthorization(deliverer: deliverer)
    }
}
