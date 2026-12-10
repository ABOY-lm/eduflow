import CoreGraphics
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

/// Reine Klassifikation einer horizontalen Trackpad-Wischbewegung
/// (Issue #15): links wischen = weiter (`+1`), rechts wischen =
/// zurück (`−1`), wie der Android-`swipeToStep`. Nur eindeutige
/// horizontale Bewegungen ab Mindeststrecke zählen — vertikales
/// Streichen oder kurzes Antippen navigiert nie.
///
/// VORZEICHEN (einzige Kalibrierstelle): `width` ist die über die
/// Geste akkumulierte `scrollingDeltaX`-Summe. Negativ (Wischen nach
/// links) ergibt den Schritt `+1`, positiv `-1` — dieselbe Lesart
/// wie eine `DragGesture`-Übersetzung. Ob `scrollingDeltaX` auf
/// einem echten Trackpad tatsächlich dieses Vorzeichen hat, muss am
/// Gerät geprüft werden; falls verkehrt, ist NUR diese Funktion zu
/// drehen (eine Zeile, unten markiert).
public enum TimetableSwipe {
    /// Mindeststrecke (Punkte) in der Breite, ab der ein Wisch zählt.
    public static let minimumDistance = 48.0

    /// Schritt aus akkumulierter Breite/Höhe, sonst `nil`
    /// (zu kurz oder nicht klar horizontal: Breite muss mindestens
    /// doppelt so groß wie die Höhe sein).
    public static func step(
        width: Double,
        height: Double,
        minimumDistance: Double = TimetableSwipe.minimumDistance
    ) -> Int? {
        let horizontal = abs(width)
        guard horizontal >= minimumDistance, horizontal >= 2 * abs(height) else { return nil }
        return width < 0 ? 1 : -1 // ← Vorzeichen-Kalibrierung (siehe oben)
    }
}

/// Phasenäquivalent zu `NSEvent.Phase` für die reine Zustandsmaschine
/// (AppKit-Mapping passiert erst in der Ansicht).
public enum TimetableSwipePhase: Equatable, Sendable {
    case began, changed, ended, cancelled, none
}

/// Entscheidung der Zustandsmaschine pro Scroll-Ereignis: Ereignis
/// unberührt durchlassen (Scrollen bleibt möglich), schlucken ohne
/// Navigation, oder schlucken und einmal um den Schritt navigieren.
public enum TimetableSwipeAction: Equatable, Sendable {
    case pass
    case consume
    case fire(Int)
}

/// Reiner Akkumulator für Trackpad-Wische über Scroll-Ereignisse
/// (Issue #15, kein AppKit): füttert `began`/`changed`-Deltas,
/// bis die Klassifikation entscheidet. Bis dahin bleibt alles
/// `.pass` (die Ansicht scrollt normal weiter); nach der
/// Entscheidung wird der Rest der Geste geschluckt (`.consume`,
/// kein erneutes Feuern), bis `ended`/`cancelled` zurücksetzt.
/// Mausrad (nicht-präzise Deltas), Momentum-Schwänze und Ereignisse
/// ohne Phase (`none`) akkumulieren nie. Ob gerade geladen wird,
/// weiß die Maschine nicht — die Lade-Sperre bleibt view-seitig
/// an der Feuer-Stelle.
public struct TimetableSwipeAccumulator {
    public private(set) var accumulatedX = 0.0
    public private(set) var accumulatedY = 0.0
    /// Schritt dieser Geste, sobald entschieden (sonst `nil`).
    public private(set) var decidedStep: Int?
    /// Ob der Rest der laufenden Geste geschluckt wird.
    public private(set) var isConsuming = false

    public init() {}

    public mutating func reset() {
        accumulatedX = 0
        accumulatedY = 0
        decidedStep = nil
        isConsuming = false
    }

    /// Ein Scroll-Ereignis füttern und die Entscheidung lesen.
    /// - `inScope`: Punkt liegt in einer erlaubten Fläche (siehe
    ///   `TimetableSwipeScope`); außerhalb wird zurückgesetzt und
    ///   durchgelassen — die Wochenmatrix scrollt so nie los.
    public mutating func feed(
        deltaX: Double,
        deltaY: Double,
        phase: TimetableSwipePhase,
        precise: Bool,
        isMomentum: Bool,
        inScope: Bool
    ) -> TimetableSwipeAction {
        guard inScope else {
            reset()
            return .pass
        }
        // Mausrad & Co: nie anfassen (außer eine entschiedene Geste
        // läuft noch — deren Rest bleibt geschluckt).
        guard precise else { return isConsuming ? .consume : .pass }
        // Momentum akkumuliert/feuert nie; als Schwanz einer
        // entschiedenen Geste wird es mit geschluckt, sonst frei.
        if isMomentum { return isConsuming ? .consume : .pass }
        switch phase {
        case .began:
            // Neue Geste beginnt immer sauber (falls ein `ended`
            // verloren ging, zählt diese Geste trotzdem frisch).
            if decidedStep == nil {
                accumulatedX = 0
                accumulatedY = 0
            }
            return accumulate(deltaX: deltaX, deltaY: deltaY)
        case .changed:
            return accumulate(deltaX: deltaX, deltaY: deltaY)
        case .ended, .cancelled:
            let wasConsuming = isConsuming
            reset()
            return wasConsuming ? .consume : .pass
        case .none:
            return isConsuming ? .consume : .pass
        }
    }

    private mutating func accumulate(deltaX: Double, deltaY: Double) -> TimetableSwipeAction {
        if decidedStep != nil {
            isConsuming = true
            return .consume
        }
        accumulatedX += deltaX
        accumulatedY += deltaY
        guard let step = TimetableSwipe.step(width: accumulatedX, height: accumulatedY) else {
            return .pass
        }
        decidedStep = step
        isConsuming = true
        return .fire(step)
    }
}

/// Reine Flächenregel für Wische (Issue #15): erlaubt ist nur, wer
/// in einer enthaltenen Fläche liegt und in keiner ausgeschlossenen
/// (Wochenmatrix in der Wochenansicht). Rechtecke in SwiftUI-
/// `global`-Koordinaten (Ursprung links oben); der Umweg vom
/// `NSEvent`-Fensterpunkt steht in `globalPoint(locationInWindow:)`.
public struct TimetableSwipeScope {
    public var includedRects: [CGRect]
    public var excludedRects: [CGRect]

    public init(includedRects: [CGRect] = [], excludedRects: [CGRect] = []) {
        self.includedRects = includedRects
        self.excludedRects = excludedRects
    }

    public func contains(_ point: CGPoint) -> Bool {
        if excludedRects.contains(where: { $0.contains(point) }) { return false }
        return includedRects.contains { $0.contains(point) }
    }

    /// Fensterpunkt (`NSEvent.locationInWindow`, Ursprung links
    /// unten im Fenster) in SwiftUI-`global`-Punkte (Ursprung links
    /// oben im Inhaltsbereich) umrechnen. Annahme: Die
    /// `global`-Ursprünge sitzen am Inhaltsbereich — am Gerät gegen
    /// die Kopfrahmen zu prüfen (gleiche Kalibrierfamilie wie das
    /// Delta-Vorzeichen oben).
    public static func globalPoint(locationInWindow: CGPoint, windowContentRect: CGRect) -> CGPoint {
        CGPoint(
            x: locationInWindow.x - windowContentRect.minX,
            y: windowContentRect.height - (locationInWindow.y - windowContentRect.minY)
        )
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
