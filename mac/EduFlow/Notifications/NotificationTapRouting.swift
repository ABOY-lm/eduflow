import Foundation
import UserNotifications

/// Notification tap routing (issue #21): a tapped notification opens
/// the screen for its category. Pure value logic (`NotificationTapCategory`,
/// `NotificationTapIntent`) and the in-memory queue
/// (`NotificationTapCoordinator`) are testable offline with stub
/// `userInfo` dictionaries — no `UNUserNotificationCenter` prompt, app
/// launch, or UI hosting needed. The system delegate
/// (`NotificationTapDelegate`) is created/registered by the app layer
/// (`EduFlowApp`), never by tests.
public enum NotificationTapCategory: String, Sendable, Equatable, CaseIterable {
    case messages
    case homework
    case grades

    /// Screen the tap opens. Messages go to the list, not the thread:
    /// `ThreadView`/`ThreadDetail` render the header's author, text,
    /// timestamp and attachment names, none of which an item id alone
    /// can supply (a thread built from the id only would show blank
    /// fields). The queued item id is retained (see
    /// `NotificationTapCoordinator.pendingMessageID` and ContentView's
    /// pending-message state) so the list screen can select/highlight
    /// the item once it consumes it; homework and grades likewise open
    /// their list with the id queued.
    public var route: Route {
        switch self {
        case .messages: return .messages
        case .homework: return .homework
        case .grades: return .grades
        }
    }
}

/// `userInfo` keys carrying the tap target on a delivered notification.
public enum NotificationTapUserInfoKeys {
    public static let category = "de.eduflow.notification.category"
    public static let itemID = "de.eduflow.notification.itemID"
}

/// A parsed notification tap: which category, which item.
public struct NotificationTapIntent: Equatable, Sendable, Hashable {
    public let category: NotificationTapCategory
    public let itemID: String

    public init(category: NotificationTapCategory, itemID: String) {
        self.category = category
        self.itemID = itemID
    }

    public var route: Route { category.route }

    /// Parse a delivered notification's `userInfo` (plus, as a fallback
    /// for notifications scheduled before tap routing existed, the
    /// request identifier, whose `…message.<id>` / `…homework.<id>` /
    /// `…grade.<id>` shape the engine already produces).
    ///
    /// Anything malformed — missing keys, wrong value types, unknown
    /// category, empty item id — yields `nil` and is ignored safely;
    /// this never traps. `userInfo` wins when both are present and valid.
    public static func fromUserInfo(
        _ userInfo: [AnyHashable: Any],
        requestIdentifier: String? = nil
    ) -> NotificationTapIntent? {
        let categoryRaw = (userInfo[NotificationTapUserInfoKeys.category] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let itemIDRaw = (userInfo[NotificationTapUserInfoKeys.itemID] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let categoryRaw,
           let category = NotificationTapCategory(rawValue: categoryRaw),
           let itemIDRaw, !itemIDRaw.isEmpty {
            return NotificationTapIntent(category: category, itemID: itemIDRaw)
        }
        if let requestIdentifier {
            return intent(requestIdentifier: requestIdentifier)
        }
        return nil
    }

    /// Fallback parse of the engine's stable request-identifier shape.
    static func intent(requestIdentifier: String) -> NotificationTapIntent? {
        let prefixes: [(String, NotificationTapCategory)] = [
            ("de.eduflow.notification.message.", .messages),
            ("de.eduflow.notification.homework.", .homework),
            ("de.eduflow.notification.grade.", .grades),
        ]
        for (prefix, category) in prefixes where requestIdentifier.hasPrefix(prefix) {
            let itemID = String(requestIdentifier.dropFirst(prefix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return itemID.isEmpty
                ? nil
                : NotificationTapIntent(category: category, itemID: itemID)
        }
        return nil
    }
}

/// In-memory queue for taps that arrive before the UI can apply them
/// (issue #21): app not running yet (cold-start tap relaunches the app
/// and the delegate fires before `ContentView` appears), logged out, or
/// onboarding. `ContentView` drains the queue on appear, on login, and
/// whenever a tap lands while it is already ready; `takePendingIntent()`
/// is apply-once — a second take returns `nil`.
///
/// One pending intent at a time: the latest tap wins, since it is the
/// user's most recent navigation intent. No persistence: the queue only
/// has to survive from delegate delivery until `ContentView` is ready
/// within the same process run. Writes happen on the main thread (the
/// delegate hops to main; `ContentView` is main), like `TokenStore`.
@Observable
public final class NotificationTapCoordinator: @unchecked Sendable {
    /// Process-lifetime queue shared between the tap delegate (created
    /// in `EduFlowApp`) and `ContentView`.
    public static let shared = NotificationTapCoordinator()

    public private(set) var pendingIntent: NotificationTapIntent?

    public init() {}

    /// Queued message item id (messages category only), for selection
    /// in the messages list once it consumes it.
    public var pendingMessageID: String? {
        guard pendingIntent?.category == .messages else { return nil }
        return pendingIntent?.itemID
    }

    public func enqueue(_ intent: NotificationTapIntent) {
        pendingIntent = intent
    }

    /// Enqueue from a notification's `userInfo`; malformed input is
    /// ignored (returns `false`, queue unchanged).
    @discardableResult
    public func enqueue(
        userInfo: [AnyHashable: Any],
        requestIdentifier: String? = nil
    ) -> Bool {
        guard let intent = NotificationTapIntent.fromUserInfo(
            userInfo, requestIdentifier: requestIdentifier
        ) else { return false }
        enqueue(intent)
        return true
    }

    /// Apply-once drain: returns the pending intent and clears it.
    public func takePendingIntent() -> NotificationTapIntent? {
        defer { pendingIntent = nil }
        return pendingIntent
    }
}

/// Receives notification taps (`didReceive`) for the app.
///
/// `UNUserNotificationCenter` holds its delegate weakly, so the app
/// registers `shared` (retained for the process lifetime) from
/// `EduFlowApp.init()` — early enough that a cold-start tap, which
/// relaunches the app, is delivered here and queued in
/// `NotificationTapCoordinator.shared` until `ContentView` applies it.
public final class NotificationTapDelegate: NSObject, UNUserNotificationCenterDelegate {
    public static let shared = NotificationTapDelegate()

    private let coordinator: NotificationTapCoordinator

    public init(coordinator: NotificationTapCoordinator = .shared) {
        self.coordinator = coordinator
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let request = response.notification.request
        let intent = NotificationTapIntent.fromUserInfo(
            request.content.userInfo,
            requestIdentifier: request.identifier
        )
        if let intent {
            let coordinator = self.coordinator
            DispatchQueue.main.async {
                coordinator.enqueue(intent)
            }
        }
        completionHandler()
    }

    /// With a delegate installed, foreground delivery is ours to decide;
    /// keep the previous look (banner plus sound) instead of suppressing
    /// notifications while the app is frontmost.
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
