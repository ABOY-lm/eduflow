import EduFlow
import Foundation
import Testing

/// Issue #15 (offline, kein Netz/Login): reine Navigationslogik für
/// Knöpfe und Wischgeste im Stundenplan. Knöpfe (`step`) und Wisch
/// (Klassifikation → `step`) müssen denselben Schritt erzeugen —
/// Tag: ±1 Tag, Woche: ±7 Tage, Heute: Anker auf heute.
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
