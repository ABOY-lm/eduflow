import SwiftUI
import UserNotifications

/// Einziger Einstieg (Paket 0).
///
/// Akzent und Theme-Mode aus der gespeicherten Wahl (Akzent fällt auf
/// Schwarz wie im Web, Theme-Mode auf System). Light/Dark/System wird
/// an der Fenster-/App-Ebene via `preferredColorScheme` angewendet.
@main
struct EduFlowApp: App {
    init() {
        // Notification taps (issue #21): register at the earliest
        // opportunity so a tap that cold-launches the app is received
        // and queued (`NotificationTapCoordinator.shared`) until
        // `ContentView` can apply it. The center holds its delegate
        // weakly; `shared` keeps it alive for the process lifetime.
        // Setting the delegate never prompts for permission.
        UNUserNotificationCenter.current().delegate = NotificationTapDelegate.shared
    }

    @State private var store = TokenStore()
    @State private var accent = Accent.stored
    @State private var themeMode = ThemeMode.stored

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(store)
                .tint(accent.color)
                .uberAccent(accent)
                .preferredColorScheme(themeMode.preferredColorScheme)
                .onReceive(NotificationCenter.default.publisher(
                    for: UserDefaults.didChangeNotification
                )) { _ in
                    accent = Accent.stored
                    themeMode = ThemeMode.stored
                }
                .onReceive(NotificationCenter.default.publisher(
                    for: .themeModeDidChange
                )) { _ in
                    themeMode = ThemeMode.stored
                }
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .toolbar) {
                Button(NSLocalizedString("common_refresh", value: "Refresh", comment: "Menü: neu laden")) {
                    RefreshCommand.post()
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}
