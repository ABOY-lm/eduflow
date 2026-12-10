import Foundation

/// Wiederkehrender Poll-Takt für die Hinweise.
///
/// Läuft **nur**, solange die App läuft und der Scheduler gestartet ist:
/// `start()` legt einen `Timer` an, `stop()` nimmt ihn wieder weg. Das
/// entspricht dem 15-Minuten-Alarm unter Android; ein Hintergrunddienst
/// auf macOS ist nicht Teil dieses Projekts.
public final class NotificationScheduler: @unchecked Sendable {
    /// 15 Minuten, wie `NotificationScheduler.kt`.
    public static let defaultInterval: TimeInterval = 15 * 60

    private let interval: TimeInterval
    private let poll: @Sendable () async -> Void
    private let lock = NSLock()
    private var timer: Timer?
    private var task: Task<Void, Never>?
    private var running = false

    /// - Parameter poll: Der Lauf selbst. Als Abschluss statt fester
    ///   Engine, damit sich der Takt ohne Netzwerk testen lässt.
    public init(
        interval: TimeInterval = NotificationScheduler.defaultInterval,
        poll: @escaping @Sendable () async -> Void
    ) {
        self.interval = interval
        self.poll = poll
    }

    /// Takt für eine Engine (der übliche Weg).
    public convenience init(
        engine: NotificationEngine,
        interval: TimeInterval = NotificationScheduler.defaultInterval
    ) {
        self.init(interval: interval) {
            _ = await engine.poll()
        }
    }

    /// Ist der Takt gerade aktiv?
    public var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return running
    }

    /// Startet den Takt. Mehrfaches Starten ändert nichts; der erste
    /// Lauf kommt nach dem Intervall (wie der Android-Alarm), ein
    /// sofortiger Lauf geht über `pollNow()`.
    public func start() {
        lock.lock()
        defer { lock.unlock() }
        guard !running else { return }
        running = true
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.fire()
        }
        // `.common` sorgt dafür, dass der Takt auch beim Scrollen und
        // beim offenen Menü weiterläuft.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Beendet den Takt. Laufende Abfragen werden nicht abgebrochen
    /// (sie schreiben höchstens eine Baseline), es startet nur nichts
    /// Neues mehr.
    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        running = false
        timer?.invalidate()
        timer = nil
    }

    /// Sofort prüfen (z.B. direkt nach `start()`), unabhängig vom Takt.
    /// Ein bereits laufender Lauf wird nicht überholt.
    public func pollNow() {
        lock.lock()
        guard task == nil else {
            lock.unlock()
            return
        }
        let poll = self.poll
        let task = Task { [weak self] in
            await poll()
            self?.finish()
        }
        self.task = task
        lock.unlock()
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: - Privat

    /// Timer-Tick: nur bei laufendem Takt und ohne offenen Lauf.
    private func fire() {
        lock.lock()
        guard running, task == nil else {
            lock.unlock()
            return
        }
        let poll = self.poll
        let task = Task { [weak self] in
            await poll()
            self?.finish()
        }
        self.task = task
        lock.unlock()
    }

    private func finish() {
        lock.lock()
        task = nil
        lock.unlock()
    }
}
