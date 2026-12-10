import EduFlow
import Foundation
import Testing

/// Offline-Tests für den Zwei-Faktor-Schritt: Ziffernfilter, erwartete
/// Länge und das lokale Ablauf-Fenster des Zwischen-Tokens.
struct TwoFactorTests {

    @Test("Ziffernfilter entfernt alles außer Ziffern und kürzt auf sechs")
    func filterKeepsDigitsOnly() {
        #expect(TwoFactorCode.filter("") == "")
        #expect(TwoFactorCode.filter("123456") == "123456")
        #expect(TwoFactorCode.filter("12 34 56") == "123456")
        #expect(TwoFactorCode.filter("12a34-56") == "123456")
        #expect(TwoFactorCode.filter("1234567890") == "123456")
        #expect(TwoFactorCode.filter("abc") == "")
        // Eingefügte Leerzeichen/Zeilenumbrüche werden nicht durchgelassen.
        #expect(TwoFactorCode.filter("\n12\t34 56 ") == "123456")
        // Nicht-ASCII-Ziffern gelten nicht als gültige Ziffern.
        #expect(TwoFactorCode.filter("١٢٣٤٥٦") == "")
    }

    @Test("Vollständig heißt genau sechs Ziffern")
    func completeNeedsSixDigits() {
        #expect(TwoFactorCode.length == 6)
        #expect(TwoFactorCode.isComplete("123456"))
        #expect(!TwoFactorCode.isComplete(""))
        #expect(!TwoFactorCode.isComplete("12345"))
        #expect(!TwoFactorCode.isComplete("12345a"))
        #expect(!TwoFactorCode.isComplete(" 123456"))
    }

    @Test("Zwischen-Token läuft nach zehn Minuten ab")
    func pendingTokenExpiresAfterTenMinutes() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let expiry = PendingTokenExpiry(issuedAt: start)
        #expect(TwoFactorCode.pendingTokenLifetime == 600)
        #expect(expiry.deadline == start.addingTimeInterval(600))
        #expect(expiry.remaining(at: start) == 600)
        #expect(expiry.remaining(at: start.addingTimeInterval(60)) == 540)
        #expect(!expiry.isExpired(at: start.addingTimeInterval(599)))
        #expect(expiry.isExpired(at: start.addingTimeInterval(600)))
        #expect(expiry.isExpired(at: start.addingTimeInterval(3_600)))
        // Nie negativ, damit die Anzeige nicht rückwärts läuft.
        #expect(expiry.remaining(at: start.addingTimeInterval(3_600)) == 0)
    }

    @Test("Countdown zeigt Minuten und Sekunden, aufgerundet")
    func countdownFormat() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let expiry = PendingTokenExpiry(issuedAt: start)
        #expect(expiry.countdown(at: start) == "10:00")
        #expect(expiry.countdown(at: start.addingTimeInterval(1)) == "9:59")
        #expect(expiry.countdown(at: start.addingTimeInterval(539)) == "1:01")
        #expect(expiry.countdown(at: start.addingTimeInterval(599.5)) == "0:01")
        #expect(expiry.countdown(at: start.addingTimeInterval(600)) == "0:00")
        #expect(expiry.countdown(at: start.addingTimeInterval(900)) == "0:00")
    }
}
