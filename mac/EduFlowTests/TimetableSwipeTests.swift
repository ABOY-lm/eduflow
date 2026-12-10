import EduFlow
import Foundation
import Testing

/// Issue #15 (offline, kein Netz/Login): reine Navigationslogik für
/// Knöpfe und Trackpad-Wische im Stundenplan. Knöpfe (`step`) und
/// Wisch (Akkumulator → `step`) müssen denselben Schritt erzeugen —
/// Tag: ±1 Tag, Woche: ±7 Tage, Heute: Anker auf heute. Der
/// Akkumulator kennt die Lade-Sperre nicht: Sie bleibt view-seitig
/// an der Feuer-Stelle des Monitors (hier nur die reine Maschine).
struct TimetableSwipeTests {

    @Test("Tagesschritt: vor/zurück und Monats-/Jahresgrenzen")
    func dayStep() {
        #expect(TimetableNavigation.shiftedDay("2024-09-02", weekMode: false, step: 1) == "2024-09-03")
        #expect(TimetableNavigation.shiftedDay("2024-09-02", weekMode: false, step: -1) == "2024-09-01")
        #expect(TimetableNavigation.shiftedDay("2024-09-30", weekMode: false, step: 1) == "2024-10-01")
        #expect(TimetableNavigation.shiftedDay("2024-12-31", weekMode: false, step: 1) == "2025-01-01")
        #expect(TimetableNavigation.shiftedDay("2024-01-01", weekMode: false, step: -1) == "2023-12-31")
        // Schaltjahr vs. Nicht-Schaltjahr.
        #expect(TimetableNavigation.shiftedDay("2024-02-28", weekMode: false, step: 1) == "2024-02-29")
        #expect(TimetableNavigation.shiftedDay("2023-02-28", weekMode: false, step: 1) == "2023-03-01")
        #expect(TimetableNavigation.shiftedDay("falsch", weekMode: false, step: 1) == "falsch")
    }

    @Test("Wochenschritt: ±7 Tage in Wochenansicht, Schritt 0 bleibt")
    func weekStep() {
        #expect(TimetableNavigation.stepDays(weekMode: false, step: 1) == 1)
        #expect(TimetableNavigation.stepDays(weekMode: false, step: -1) == -1)
        #expect(TimetableNavigation.stepDays(weekMode: true, step: 1) == 7)
        #expect(TimetableNavigation.stepDays(weekMode: true, step: -1) == -7)
        #expect(TimetableNavigation.stepDays(weekMode: true, step: 0) == 0)
        #expect(TimetableNavigation.shiftedDay("2024-09-02", weekMode: true, step: 1) == "2024-09-09")
        #expect(TimetableNavigation.shiftedDay("2024-09-02", weekMode: true, step: -1) == "2024-08-26")
        #expect(TimetableNavigation.shiftedDay("2024-02-26", weekMode: true, step: 1) == "2024-03-04")
        #expect(TimetableNavigation.shiftedDay("falsch", weekMode: true, step: 1) == "falsch")
    }

    @Test("Wisch links = weiter (+1), Wisch rechts = zurück (−1)")
    func swipeDirection() {
        #expect(TimetableSwipe.step(width: -80, height: 10) == 1)
        #expect(TimetableSwipe.step(width: 80, height: -10) == -1)
        // Genau an der Mindeststrecke zählt noch.
        #expect(TimetableSwipe.step(width: -48, height: 0) == 1)
        #expect(TimetableSwipe.step(width: 48, height: 0) == -1)
        // Eigene Schwelle (die Geste startet darunter, Klassifikation entscheidet).
        #expect(TimetableSwipe.step(width: -20, height: 0, minimumDistance: 16) == 1)
    }

    @Test("Kurze oder überwiegend vertikale Bewegung ist kein Wisch")
    func swipeRejects() {
        #expect(TimetableSwipe.step(width: -47.9, height: 0) == nil)
        #expect(TimetableSwipe.step(width: 0, height: 0) == nil)
        #expect(TimetableSwipe.step(width: 10, height: 100) == nil)
        #expect(TimetableSwipe.step(width: -100, height: 100) == nil)
        // Horizontale Dominanz: |breit| muss mindestens doppelt |hoch| sein.
        #expect(TimetableSwipe.step(width: -60, height: 40) == nil)
        #expect(TimetableSwipe.step(width: -60, height: 30) == 1)
        #expect(TimetableSwipe.step(width: 60, height: -31) == nil)
    }

    @Test("Wisch und Knöpfe landen auf demselben Tag")
    func swipeMatchesButtons() {
        for weekMode in [false, true] {
            let left = TimetableSwipe.step(width: -120, height: 8)
            let right = TimetableSwipe.step(width: 120, height: -8)
            #expect(left == 1)
            #expect(right == -1)
            if let left, let right {
                #expect(
                    TimetableNavigation.shiftedDay("2024-09-04", weekMode: weekMode, step: left)
                        == TimetableNavigation.shiftedDay("2024-09-04", weekMode: weekMode, step: 1)
                )
                #expect(
                    TimetableNavigation.shiftedDay("2024-09-04", weekMode: weekMode, step: right)
                        == TimetableNavigation.shiftedDay("2024-09-04", weekMode: weekMode, step: -1)
                )
            }
        }
        // Konkret: Tag ±1, Woche ±7.
        #expect(TimetableNavigation.shiftedDay("2024-09-04", weekMode: false, step: 1) == "2024-09-05")
        #expect(TimetableNavigation.shiftedDay("2024-09-04", weekMode: true, step: 1) == "2024-09-11")
        #expect(TimetableNavigation.shiftedDay("2024-09-04", weekMode: true, step: -1) == "2024-08-28")
    }

    // MARK: - Akkumulator (reine Zustandsmaschine über Scroll-Ereignisse)

    private func feed(
        _ acc: inout TimetableSwipeAccumulator,
        _ dx: Double, _ dy: Double, _ phase: TimetableSwipePhase,
        precise: Bool = true, momentum: Bool = false, inScope: Bool = true
    ) -> TimetableSwipeAction {
        acc.feed(deltaX: dx, deltaY: dy, phase: phase, precise: precise, isMomentum: momentum, inScope: inScope)
    }

    @Test("Wisch links über mehrere Ereignisse feuert einmal weiter, Rest wird geschluckt")
    func accumulatorLeftFiresOnce() {
        var acc = TimetableSwipeAccumulator()
        #expect(feed(&acc, -10, 0, .began) == .pass)
        #expect(feed(&acc, -20, 2, .changed) == .pass)
        // Summe −55/0: Entscheidung, genau einmal.
        #expect(feed(&acc, -25, -2, .changed) == .fire(1))
        #expect(feed(&acc, -30, 0, .changed) == .consume)
        #expect(feed(&acc, -5, 0, .ended) == .consume)
        #expect(acc.decidedStep == nil)
        #expect(acc.accumulatedX == 0)
        // Neue Geste nach `ended` darf wieder feuern.
        #expect(feed(&acc, -60, 0, .began) == .fire(1))
        #expect(feed(&acc, 0, 0, .ended) == .consume)
    }

    @Test("Wisch rechts feuert zurück; Abbrechen setzt für die nächste Geste frei")
    func accumulatorRightAndCancel() {
        var acc = TimetableSwipeAccumulator()
        #expect(feed(&acc, 15, 0, .began) == .pass)
        #expect(feed(&acc, 40, 1, .changed) == .fire(-1))
        #expect(feed(&acc, 10, 0, .cancelled) == .consume)
        #expect(acc.decidedStep == nil)
        #expect(feed(&acc, -55, 0, .began) == .fire(1))
    }

    @Test("Kurzer Wisch feuert nie und lässt alles durch")
    func accumulatorBelowThreshold() {
        var acc = TimetableSwipeAccumulator()
        #expect(feed(&acc, -10, 0, .began) == .pass)
        #expect(feed(&acc, -10, 0, .changed) == .pass)
        #expect(feed(&acc, -10, 0, .changed) == .pass)
        #expect(feed(&acc, 0, 0, .ended) == .pass)
        #expect(acc.decidedStep == nil)
        #expect(acc.accumulatedX == 0)
    }

    @Test("Vertikal-dominantes Streichen feuert und schluckt nie")
    func accumulatorVerticalDominant() {
        var acc = TimetableSwipeAccumulator()
        #expect(feed(&acc, 5, -30, .began) == .pass)
        #expect(feed(&acc, -20, -60, .changed) == .pass)
        // Summen −85/−80: Breite < 2× Höhe, kein Feuer.
        #expect(feed(&acc, -70, 10, .changed) == .pass)
        #expect(feed(&acc, 0, 0, .ended) == .pass)
        #expect(acc.decidedStep == nil)
        #expect(!acc.isConsuming)
    }

    @Test("Mausrad (nicht-präzise Deltas) wird nie akkumuliert")
    func accumulatorIgnoresMouseWheel() {
        var acc = TimetableSwipeAccumulator()
        #expect(feed(&acc, -100, 0, .changed, precise: false) == .pass)
        #expect(acc.accumulatedX == 0)
        #expect(feed(&acc, -100, 0, .none, precise: false) == .pass)
        // Danach zählt eine echte Trackpad-Geste normal.
        #expect(feed(&acc, -30, 0, .began) == .pass)
        #expect(feed(&acc, -30, 0, .changed) == .fire(1))
    }

    @Test("Momentum akkumuliert und feuert nie; Schwanz einer gefeuerten Geste wird geschluckt")
    func accumulatorIgnoresMomentum() {
        var acc = TimetableSwipeAccumulator()
        #expect(feed(&acc, -20, 0, .began) == .pass)
        #expect(feed(&acc, -20, 0, .changed, momentum: true) == .pass)
        #expect(acc.accumulatedX == -20)
        #expect(feed(&acc, -30, 0, .changed) == .fire(1))
        #expect(feed(&acc, -100, 0, .changed, momentum: true) == .consume)
        #expect(feed(&acc, 0, 0, .ended) == .consume)
        // Reiner Momentum-Schwanz ohne Geste: frei durchlassen.
        #expect(feed(&acc, -100, 0, .changed, momentum: true) == .pass)
        #expect(acc.decidedStep == nil)
    }

    @Test("Außerhalb der Wischfläche: kein Feuern, Akkumulator wird zurückgesetzt")
    func accumulatorOutOfScope() {
        var acc = TimetableSwipeAccumulator()
        #expect(feed(&acc, -30, 0, .began) == .pass)
        #expect(feed(&acc, -50, 0, .changed, inScope: false) == .pass)
        #expect(acc.accumulatedX == 0)
        #expect(acc.decidedStep == nil)
        // Perfekter Wisch komplett außerhalb: nichts.
        #expect(feed(&acc, -120, 0, .began, inScope: false) == .pass)
        #expect(feed(&acc, -120, 0, .changed, inScope: false) == .pass)
        #expect(acc.decidedStep == nil)
    }

    @Test("Flächenregel: Matrix schlägt alles, Kopf/Liste sind drin, draußen ist draußen")
    func scopeContains() {
        let header = CGRect(x: 0, y: 0, width: 400, height: 80)
        let list = CGRect(x: 0, y: 100, width: 400, height: 400)
        let matrix = CGRect(x: 0, y: 100, width: 400, height: 400)
        let scope = TimetableSwipeScope(includedRects: [header, list], excludedRects: [matrix])
        #expect(scope.contains(CGPoint(x: 10, y: 10))) // Kopf
        #expect(!scope.contains(CGPoint(x: 10, y: 150))) // Matrix (trotz Liste darunter)
        #expect(!scope.contains(CGPoint(x: 10, y: 90))) // Lücke zwischen Kopf und Liste
        #expect(!scope.contains(CGPoint(x: 500, y: 10))) // daneben
        // Ohne Matrix-Rechteck (Tagesansicht) ist die Liste wieder drin.
        let dayScope = TimetableSwipeScope(includedRects: [header, list], excludedRects: [])
        #expect(dayScope.contains(CGPoint(x: 10, y: 150)))
        #expect(!TimetableSwipeScope().contains(CGPoint(x: 10, y: 10)))
    }

    @Test("Fensterpunkt → global: Y wird über den Inhaltsbereich gespiegelt")
    func scopeGlobalPoint() {
        // Inhaltsbereich ab Titelzeile (minY 28), 600 hoch; Punkt 2pt
        // über Inhaltsunterkante → global fast ganz unten (598).
        let content = CGRect(x: 0, y: 28, width: 800, height: 600)
        let point = TimetableSwipeScope.globalPoint(
            locationInWindow: CGPoint(x: 50, y: 30), windowContentRect: content)
        #expect(point.x == 50)
        #expect(point.y == 598)
    }

    @Test("Heute-Erkennung: Tag direkt, Woche über Tagesfahnen")
    func todayHelpers() {
        #expect(TimetableNavigation.isToday(day: "2024-09-02", today: "2024-09-02"))
        #expect(!TimetableNavigation.isToday(day: "2024-09-03", today: "2024-09-02"))
        #expect(!TimetableNavigation.weekContainsToday(days: []))

        var today = TimetableWeekDay()
        today.isToday = true
        var other = TimetableWeekDay()
        other.isToday = false
        #expect(TimetableNavigation.weekContainsToday(days: [other, today]))
        #expect(!TimetableNavigation.weekContainsToday(days: [other]))
    }

    @Test("ViewModel: Heute-Zustand folgt Modus und Anker")
    @MainActor
    func viewModelTodayState() {
        let vm = TimetableViewModel(store: TokenStore())
        let today = TimetableDates.today()

        vm.weekMode = false
        vm.day = today
        #expect(vm.isShowingToday)
        vm.day = TimetableDates.shifted(today, days: 1)
        #expect(!vm.isShowingToday)

        // Woche: ohne geladene Antwort kein Heute (Knopf bleibt aktiv),
        // mit Fahne am heutigen Tag schon, ohne Fahne nicht.
        vm.weekMode = true
        vm.weekResponse = TimetableWeekResponse()
        #expect(!vm.isShowingToday)

        var todayDay = TimetableWeekDay()
        todayDay.isToday = true
        var weekWithToday = TimetableWeekResponse()
        weekWithToday.days = [todayDay]
        vm.weekResponse = weekWithToday
        #expect(vm.isShowingToday)

        var otherDay = TimetableWeekDay()
        otherDay.isToday = false
        var weekWithoutToday = TimetableWeekResponse()
        weekWithoutToday.days = [otherDay]
        vm.weekResponse = weekWithoutToday
        #expect(!vm.isShowingToday)
    }
}
