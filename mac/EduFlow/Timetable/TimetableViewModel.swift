import Foundation

/// Tages- und Wochen-Datumshilfen (ISO `YYYY-MM-DD`). Reine Logik.
public enum TimetableDates {
    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    public static func today() -> String {
        formatter.string(from: Date())
    }

    public static func shifted(_ iso: String, days: Int) -> String {
        guard let date = formatter.date(from: iso) else { return iso }
        let shifted = Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
        return formatter.string(from: shifted)
    }
}

/// Reine Navigationslogik für Tag/Woche. Knöpfe und Wischgeste
/// laufen über dieselben Schritte, damit beide gleich navigieren.
public enum TimetableNavigation {
    /// Tage pro Schritt: ein Tag in der Tagesansicht, eine Woche
    /// (7 Tage) in der Wochenansicht.
    public static func stepDays(weekMode: Bool, step: Int) -> Int {
        weekMode ? step * 7 : step
    }

    public static func shiftedDay(_ day: String, weekMode: Bool, step: Int) -> String {
        TimetableDates.shifted(day, days: stepDays(weekMode: weekMode, step: step))
    }

    /// Ist der gezeigte Tag heute (Tagesansicht: Anker gleich heute)?
    public static func isToday(day: String, today: String) -> Bool {
        day == today
    }

    /// Enthält die geladene Woche heute? In der Wochenansicht ist der
    /// Anker nur irgendein Tag der Woche, darum zählt die Fahne an
    /// den Tagesobjekten (leer vor dem ersten Laden = nicht heute).
    public static func weekContainsToday(days: [TimetableWeekDay]) -> Bool {
        days.contains { $0.isToday }
    }
}

/// Reine Klassifikation einer horizontalen Wischbewegung (Issue #15):
/// links wischen = weiter (`+1`), rechts wischen = zurück (`−1`),
/// wie der Android-`swipeToStep`. Nur eindeutige horizontale
/// Bewegungen ab Mindeststrecke zählen — vertikales Ziehen oder
/// kurzes Antippen navigiert nie.
public enum TimetableSwipe {
    /// Mindeststrecke (Punkte) in der Breite, ab der ein Wisch zählt.
    public static let minimumDistance = 48.0

    /// Schritt aus der Endübersetzung einer Geste, sonst `nil`
    /// (zu kurz oder nicht klar horizontal: Breite muss mindestens
    /// doppelt so groß wie die Höhe sein).
    public static func step(
        width: Double,
        height: Double,
        minimumDistance: Double = TimetableSwipe.minimumDistance
    ) -> Int? {
        let horizontal = abs(width)
        guard horizontal >= minimumDistance, horizontal >= 2 * abs(height) else { return nil }
        return width < 0 ? 1 : -1
    }
}

/// Stundenplan-Logik (Tag mit Zurück/Heute/Weiter, Woche in
/// Sieben-Tage-Schritten, Heute springt in die aktuelle Woche).
@MainActor
@Observable
public final class TimetableViewModel {
    public var weekMode = false
    public var day: String
    public var dayResponse = TimetableDayResponse()
    public var weekResponse = TimetableWeekResponse()
    public var isLoading = false
    public var error: APIError?
    /// Zeitpunkt der zuletzt geladenen Antwort, falls sie aus dem lokalen
    /// Cache kam (Backend neu gestartet oder nicht erreichbar).
    public var cachedAt: Date?

    private let store: TokenStore

    public init(store: TokenStore) {
        self.store = store
        day = TimetableDates.today()
    }

    public func load(refresh: Bool = false, onSessionExpired: () -> Void) async {
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            if weekMode {
                let loaded = try await repo().week(day, refresh: refresh)
                weekResponse = loaded.response
                cachedAt = loaded.savedAt
            } else {
                let loaded = try await repo().day(day, refresh: refresh)
                dayResponse = loaded.response
                cachedAt = loaded.savedAt
            }
        } catch let apiError as APIError {
            if SessionRecovery.forceLogout(error: apiError, isLoggedIn: store.isLoggedIn) {
                store.clear()
                onSessionExpired()
            } else {
                self.error = apiError
            }
        } catch {
            self.error = APIError(
                code: ErrorCodes.upstream,
                message: APIError.englishFallback(for: ErrorCodes.upstream)
            )
        }
    }

    /// Ob die sichtbare Periode heute enthält (Tag: Anker ist heute;
    /// Woche: ein geladener Tag ist als heute markiert). Steuert den
    /// Heute-Knopf: aktiv hebt er sich ab, auf heute deaktiviert er.
    public var isShowingToday: Bool {
        weekMode
            ? TimetableNavigation.weekContainsToday(days: weekResponse.days)
            : TimetableNavigation.isToday(day: day, today: TimetableDates.today())
    }

    public func step(_ days: Int, onSessionExpired: () -> Void) async {
        day = TimetableNavigation.shiftedDay(day, weekMode: weekMode, step: days)
        await load(onSessionExpired: onSessionExpired)
    }

    public func goToday(onSessionExpired: () -> Void) async {
        day = TimetableDates.today()
        await load(onSessionExpired: onSessionExpired)
    }

    private func repo() -> TimetableRepository {
        TimetableRepository(client: store.makeClient())
    }
}
