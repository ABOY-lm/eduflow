import Foundation

/// Regeln für das Zwei-Faktor-Feld: reine Ziffern und die vom Server
/// erwartete Länge (sechsstellig, siehe Demo-Code `123456` in
/// `auth.service.ts` und den Platzhalter im Web).
public enum TwoFactorCode {
    /// Erwartete Länge des Codes.
    public static let length = 6

    /// Gültigkeitsfenster des Zwischen-Tokens: der Server legt
    /// `expiresAt` auf zehn Minuten nach der Anmeldung.
    public static let pendingTokenLifetime: TimeInterval = 10 * 60

    /// Nur Ziffern, höchstens `length` Stellen — filtert Einfügen aus
    /// der Zwischenablage und Tastatureingaben gleichermaßen.
    public static func filter(_ raw: String) -> String {
        String(raw.filter { $0.isASCII && $0.isWholeNumber }.prefix(length))
    }

    /// Vollständiger Code (genau `length` Ziffern)?
    public static func isComplete(_ code: String) -> Bool {
        code.count == length && code.allSatisfy { $0.isASCII && $0.isWholeNumber }
    }
}

/// Lokal mitlaufende Ablaufuhr für das Zwischen-Token. Die Anmeldung
/// liefert kein Ablaufdatum mit, deshalb zählt die Ansicht ab dem
/// Erscheinen des Code-Schritts zehn Minuten herunter.
public struct PendingTokenExpiry: Sendable, Equatable {
    /// Zeitpunkt, an dem der Server den Zwischen-Token ablehnt.
    public let deadline: Date

    public init(issuedAt: Date, lifetime: TimeInterval = TwoFactorCode.pendingTokenLifetime) {
        deadline = issuedAt.addingTimeInterval(lifetime)
    }

    /// Verbleibende Sekunden (nie negativ).
    public func remaining(at now: Date) -> TimeInterval {
        max(0, deadline.timeIntervalSince(now))
    }

    public func isExpired(at now: Date) -> Bool {
        remaining(at: now) <= 0
    }

    /// Anzeige „m:ss" für den Countdown, aufgerundet, damit die letzte
    /// Sekunde sichtbar bleibt, und bei Ablauf bei „0:00" stehen bleibt.
    public func countdown(at now: Date) -> String {
        let total = Int(remaining(at: now).rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
