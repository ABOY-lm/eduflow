import AppKit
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

    /// Ist das Tastenereignis ⌘R? Genau Command, keine Zusatztasten und
    /// keine Wiederholung beim Gedrückthalten (sonst feuert es mehrfach).
    /// Caps Lock, fn und Ziffernblock zählen nicht mit (wie bei
    /// Menü-Kürzeln üblich); das physische R greift auch bei fremdem
    /// Tastaturlayout.
    public static func matches(_ event: NSEvent) -> Bool {
        guard !event.isARepeat else { return false }
        let flags = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        guard flags == .command else { return false }
        if event.keyCode == Self.rKeyCode {
            return true
        }
        return event.charactersIgnoringModifiers?.lowercased() == "r"
    }

    /// Physische R-Taste (ANSI/ISO/JIS gleich), damit ⌘R auch bei einem
    /// nicht-lateinischen Layout ankommt.
    static let rKeyCode: UInt16 = 15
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

/// Unsichtbar in `ContentView`: nimmt ⌘R an, solange jemand angemeldet ist.
///
/// Lokale Beobachter laufen im Haupt-Thread und vor der Menübehandlung. Das
/// Ereignis wird geschluckt, damit macOS keinen Warnton spielt; ohne
/// Anmeldung bleibt es unangetastet.
struct RefreshShortcutMonitor: NSViewRepresentable {
    let isEnabled: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(isEnabled: isEnabled)
    }

    func makeNSView(context: Context) -> NSView {
        context.coordinator.start()
        return NSView(frame: .zero)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.isEnabled = isEnabled
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class Coordinator {
        var isEnabled: Bool
        private var monitor: Any?

        init(isEnabled: Bool) {
            self.isEnabled = isEnabled
        }

        deinit {
            stop()
        }

        func start() {
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, self.isEnabled, RefreshCommand.matches(event) else {
                    return event
                }
                RefreshCommand.post()
                return nil
            }
        }

        func stop() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
            monitor = nil
        }
    }
}
