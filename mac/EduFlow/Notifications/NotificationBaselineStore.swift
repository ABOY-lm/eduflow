import Foundation

/// Gemerkte Kennungen der zuletzt gesehenen Einträge (eine Baseline je
/// Kategorie).
///
/// **Wozu:** Der Poller soll nur melden, was seit dem letzten Lauf neu
/// ist. Beim allerersten Lauf wäre sonst alles „neu“ — deshalb schreibt
/// er dort nur die Baseline und benachrichtigt nichts (wie Android).
///
/// **Wo:** `UserDefaults`, wie die übrigen Anzeige-Einstellungen der App;
/// kein Geheimnis, keine Schuldaten, nur Kennungen. Für Tests gibt es
/// `isolated(_:)` mit einer eigenen Suite, damit Läufe weder die echten
/// Werte anfassen noch sich gegenseitig beeinflussen.
public final class NotificationBaselineStore: @unchecked Sendable {
    private enum Keys {
        static let messages = "de.eduflow.notifications.messages"
        static let homework = "de.eduflow.notifications.homework"
        static let grades = "de.eduflow.notifications.grades"
    }

    private let defaults: UserDefaults
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Für Tests: eigene `UserDefaults`-Suite statt der App-Defaults.
    public static func isolated(_ defaults: UserDefaults) -> NotificationBaselineStore {
        NotificationBaselineStore(defaults: defaults)
    }

    // MARK: - Lesen: `nil` heißt „noch keine Baseline“

    /// Bekannte Nachrichten-Kennungen; `nil` beim allerersten Lauf.
    public func messageIDs() -> Set<Int>? {
        lock.lock()
        defer { lock.unlock() }
        guard let raw = defaults.array(forKey: Keys.messages) as? [Int] else { return nil }
        return Set(raw)
    }

    /// Bekannte Hausaufgaben-Kennungen; `nil` beim allerersten Lauf.
    public func homeworkIDs() -> Set<Int>? {
        lock.lock()
        defer { lock.unlock() }
        guard let raw = defaults.array(forKey: Keys.homework) as? [Int] else { return nil }
        return Set(raw)
    }

    /// Bekannte Noten-Kennungen (roh, Zahlen und Zeichenketten gemischt);
    /// `nil` beim allerersten Lauf.
    public func gradeIDs() -> Set<String>? {
        lock.lock()
        defer { lock.unlock() }
        guard let raw = defaults.array(forKey: Keys.grades) as? [String] else { return nil }
        return Set(raw)
    }

    // MARK: - Schreiben

    public func saveMessageIDs(_ ids: some Sequence<Int>) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(Array(Set(ids)), forKey: Keys.messages)
    }

    public func saveHomeworkIDs(_ ids: some Sequence<Int>) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(Array(Set(ids)), forKey: Keys.homework)
    }

    public func saveGradeIDs(_ ids: some Sequence<String>) {
        lock.lock()
        defer { lock.unlock() }
        defaults.set(Array(Set(ids)), forKey: Keys.grades)
    }

    /// Alles vergessen (z.B. nach einem Kontowechsel): der nächste Lauf
    /// ist wieder ein Erstlauf und benachrichtigt nichts.
    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        defaults.removeObject(forKey: Keys.messages)
        defaults.removeObject(forKey: Keys.homework)
        defaults.removeObject(forKey: Keys.grades)
    }
}
