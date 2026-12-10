import Foundation
import UserNotifications

/// Freigabe für lokale Hinweise — unabhängig vom System-Typ, damit Tests
/// den Zustand ohne `UNUserNotificationCenter` setzen können (der echte
/// Center fragt sonst beim Testlauf den Benutzer).
public enum NotificationAuthorization: String, Sendable, CaseIterable {
    case notDetermined
    case denied
    case authorized
    case provisional

    /// Darf die App Hinweise einblenden?
    public var allowsDelivery: Bool {
        self == .authorized || self == .provisional
    }
}

/// Ein lokaler Hinweis, fertig zum Einreihen (Titel plus Text).
///
/// `id` ist zugleich die Kennung der Anfrage: gleiche Kennung ersetzt
/// einen noch sichtbaren Hinweis, statt ihn zu verdoppeln.
///
/// `category`/`itemID` describe the item the notification is about
/// (issue #21, notification taps). They travel in the system
/// notification's `userInfo` (see `userInfo`) so the tap handler can
/// route to the matching screen; both are optional so payloads built
/// without a target item (and older call sites) keep working.
public struct NotificationPayload: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let body: String
    public let category: NotificationTapCategory?
    public let itemID: String?

    public init(
        id: String,
        title: String,
        body: String,
        category: NotificationTapCategory? = nil,
        itemID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.category = category
        self.itemID = itemID
    }

    /// `userInfo` for the system notification: namespaced category and
    /// item id, empty when the payload has no target item.
    public var userInfo: [String: String] {
        var info: [String: String] = [:]
        if let category {
            info[NotificationTapUserInfoKeys.category] = category.rawValue
        }
        if let itemID, !itemID.isEmpty {
            info[NotificationTapUserInfoKeys.itemID] = itemID
        }
        return info
    }
}

/// Kategorien aus dem Issue (Parität zu Android: Nachrichten,
/// Hausaufgaben, Noten). Ein `OptionSet` erlaubt „nur diese hier“ ohne
/// drei einzelne Schalter.
public struct NotificationCategories: OptionSet, Sendable, Hashable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let messages = NotificationCategories(rawValue: 1 << 0)
    public static let homework = NotificationCategories(rawValue: 1 << 1)
    public static let grades = NotificationCategories(rawValue: 1 << 2)

    /// Standard: alles an (Issue: „defaulting to enabled“).
    public static let all: NotificationCategories = [.messages, .homework, .grades]
    public static let none: NotificationCategories = []
}

/// Zugang zu Freigabe und Hinweisen.
///
/// Die Engine kennt nur dieses Protokoll; die App benutzt die
/// System-Umsetzung, Tests einen Recorder. So läuft kein Test gegen den
/// echten `UNUserNotificationCenter` (und öffnet keinen Systemdialog).
public protocol NotificationDelivering: Sendable {
    /// Aktueller Freigabestatus (fragt nichts an).
    func authorizationStatus() async -> NotificationAuthorization

    /// Einmalige Anfrage beim Benutzer; `true`, wenn Hinweise erlaubt sind.
    func requestAuthorization() async -> Bool

    /// Einen Hinweis einreihen. Ohne Freigabe bleibt der Aufruf folgenlos.
    func deliver(_ payload: NotificationPayload) async
}

/// System-Umsetzung über `UNUserNotificationCenter`.
public struct SystemNotificationDeliverer: NotificationDelivering {
    public init() {}

    public func authorizationStatus() async -> NotificationAuthorization {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return NotificationAuthorization(status: settings.authorizationStatus)
    }

    @discardableResult
    public func requestAuthorization() async -> Bool {
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    public func deliver(_ payload: NotificationPayload) async {
        let content = UNMutableNotificationContent()
        content.title = payload.title
        content.body = payload.body
        content.sound = .default
        // Tap routing (issue #21): category + item id ride along in
        // `userInfo`; the delegate reads them back when the user taps.
        var userInfo: [AnyHashable: Any] = [:]
        for (key, value) in payload.userInfo {
            userInfo[key] = value
        }
        content.userInfo = userInfo
        let request = UNNotificationRequest(
            identifier: payload.id,
            content: content,
            trigger: nil
        )
        // Ein nicht freigegebener Hinweis ist kein Fehler der App: der
        // Scheduler läuft weiter und die Baseline bleibt aktuell.
        try? await UNUserNotificationCenter.current().add(request)
    }
}

extension NotificationAuthorization {
    /// Abbildung des System-Status. Unbekannte künftige Werte gelten als
    /// „noch nicht entschieden“ und werden nicht als Freigabe gewertet.
    public init(status: UNAuthorizationStatus) {
        switch status {
        case .notDetermined:
            self = .notDetermined
        case .denied:
            self = .denied
        case .authorized:
            self = .authorized
        case .provisional:
            self = .provisional
        @unknown default:
            self = .notDetermined
        }
    }
}

/// Texte der Hinweise. Schlüssel wie unter Android
/// (`values/strings.xml`), damit eine spätere Katalog-Runde sie ohne
/// Umschlüsseln aufnimmt; bis dahin gilt der englische Quelltext.
enum NotificationStrings {
    static var newMessageTitle: String {
        NSLocalizedString(
            "notif_new_message_title",
            value: "New message",
            comment: "Notification: title for a new message"
        )
    }

    static var newMessageFallback: String {
        NSLocalizedString(
            "notif_new_message_fallback",
            value: "You have a new message",
            comment: "Notification: body when the message has no text"
        )
    }

    static var newHomeworkTitle: String {
        NSLocalizedString(
            "notif_new_homework_title",
            value: "New homework",
            comment: "Notification: title for new homework"
        )
    }

    static var newGradeTitle: String {
        NSLocalizedString(
            "notif_new_grade_title",
            value: "New grade",
            comment: "Notification: title for a new grade"
        )
    }
}
