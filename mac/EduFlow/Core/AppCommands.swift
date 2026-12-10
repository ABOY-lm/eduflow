import SwiftUI

// MARK: - ⌘R („neu laden") ohne Scene-Zugriff

/// App-weites Neulade-Kommando für die sichtbare Seite.
///
/// Der klassische Weg wäre ein Menüeintrag am `Scene` (`.commands`); die
/// Szene (`EduFlowApp`) liegt außerhalb dieses Pakets. Deshalb nimmt ein
/// lokaler Tastatur-Beobachter ⌘R an und meldet es per Notification an die
/// gerade angezeigte Seite — app-weit, unabhängig vom Fokus und genau
/// einmal pro Tastendruck, wie ein Menü-Command.
///
/// Seiten, die nicht zuhören (Login, Einstellungen, Geräte), bleiben
/// unverändert; sie haben entweder keine Datenliste oder einen eigenen Weg.
public enum RefreshCommand {
    /// Meldung „die sichtbare Seite soll neu laden".
    public static let notification = Notification.Name("de.eduflow.refreshCommand")

    /// Meldet den Wunsch an die sichtbare Seite (läuft im Haupt-Thread).
    public static func post() {
        NotificationCenter.default.post(name: notification, object: nil)
    }

}

/// Ein Neulade-Lauf pro Seite, nie zwei gleichzeitig.
///
/// Knopf, Ziehgeste (`.refreshable`) und ⌘R laufen alle hier durch: lösen
/// zwei Wege im selben Moment aus, gewinnt der erste Aufruf und der zweite
/// wird verworfen. Am Ladeverhalten selbst ändert das nichts — jede Seite
/// lädt weiterhin mit `refresh: true`; nur die Doppel-Anfrage entfällt.
@MainActor
@Observable
public final class RefreshGate {
    /// Läuft gerade ein Neuladen? Solange ja, ist der Knopf gesperrt.
    public private(set) var isRunning = false

    public init() {}

    /// Führt `work` aus, sofern kein Neuladen läuft. `false` = verworfen.
    @discardableResult
    public func run(_ work: @MainActor () async -> Void) async -> Bool {
        guard !isRunning else { return false }
        isRunning = true
        defer { isRunning = false }
        await work()
        return true
    }
}

extension View {
    /// Reagiert auf ⌘R (siehe `RefreshCommand`). Die sichtbare Seite ist die
    /// einzige, die zuhört — alle anderen sind nicht im Baum.
    @MainActor
    public func onRefreshCommand(_ action: @escaping @MainActor () -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: RefreshCommand.notification)) { _ in
            action()
        }
    }
}
