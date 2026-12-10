import Foundation

/// Wiring between the wave-1 notification engine and the app lifecycle
/// (issue #10): when the scheduler may run, when permission is asked
/// for, and where System Settings can re-enable it. Everything here
/// works through the injectable `NotificationDelivering` abstraction,
/// so tests never touch the real `UNUserNotificationCenter`.

/// The scheduler runs only while the user is logged in and at least
/// one notification category is enabled. Logged out or fully disabled
/// means: no polling at all.
public enum NotificationLifecycle {
    public static func shouldRun(isLoggedIn: Bool, categories: NotificationCategories) -> Bool {
        isLoggedIn && categories != .none
    }
}

/// Permission request flow, shared by the settings toggles and the
/// first scheduler start (toggles default on, so the start is the
/// first enable for users who never visit the toggle).
///
/// Asks the system only when the status is still `notDetermined`
/// (the first enable). Once the user has denied, macOS will not show
/// the prompt again, so re-asking is pointless — the settings UI
/// explains the denied state and links to System Settings instead.
public enum NotificationPermissionFlow {
    @discardableResult
    public static func ensureAuthorization(
        deliverer: NotificationDelivering
    ) async -> NotificationAuthorization {
        let status = await deliverer.authorizationStatus()
        guard status == .notDetermined else { return status }
        _ = await deliverer.requestAuthorization()
        return await deliverer.authorizationStatus()
    }
}

/// Entry point into the macOS Notifications pane of System Settings,
/// shown when permission was denied and only the user can undo that.
public enum NotificationSystemSettings {
    public static let notificationsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.notifications")
        ?? URL(fileURLWithPath: "/System/Applications/System Settings.app")
}

/// Owns the running `NotificationScheduler` and keeps it in sync with
/// login state and the enabled categories.
///
/// `sync(isLoggedIn:categories:)` is idempotent: while logged in with
/// at least one category enabled a scheduler runs (restarted only when
/// the category set changes, so toggling one category does not pile up
/// timers); logged out or fully disabled stops it. A fresh start polls
/// immediately to establish the baseline; a category-only change just
/// restarts the timer and waits for the next tick.
///
/// A fresh start also fires the one-time permission request through
/// the injected deliverer (fire-and-forget, after `pollNow()` so the
/// baseline is never blocked on the system dialog). The request
/// itself is a no-op unless the status is still `notDetermined` —
/// see `NotificationPermissionFlow`. Only the app layer supplies the
/// system deliverer; this file never touches
/// `UNUserNotificationCenter` directly and never prompts at init.
public final class NotificationSchedulerController: @unchecked Sendable {
    private let deliverer: NotificationDelivering
    private let makeScheduler: @Sendable (NotificationCategories) -> NotificationScheduler
    private let lock = NSLock()
    private var scheduler: NotificationScheduler?
    private var storedActiveCategories: NotificationCategories = .none

    public init(
        deliverer: NotificationDelivering,
        makeScheduler: @escaping @Sendable (NotificationCategories) -> NotificationScheduler
    ) {
        self.deliverer = deliverer
        self.makeScheduler = makeScheduler
    }

    public var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return scheduler?.isRunning ?? false
    }

    /// Categories of the running scheduler (`.none` when stopped).
    public var activeCategories: NotificationCategories {
        lock.lock()
        defer { lock.unlock() }
        return storedActiveCategories
    }

    public func sync(isLoggedIn: Bool, categories: NotificationCategories) {
        lock.lock()
        defer { lock.unlock() }
        guard NotificationLifecycle.shouldRun(isLoggedIn: isLoggedIn, categories: categories) else {
            scheduler?.stop()
            scheduler = nil
            storedActiveCategories = .none
            return
        }
        if let running = scheduler, running.isRunning, storedActiveCategories == categories {
            return
        }
        let wasRunning = scheduler?.isRunning ?? false
        let previous = scheduler
        let replacement = makeScheduler(categories)
        scheduler = replacement
        storedActiveCategories = categories
        previous?.stop()
        replacement.start()
        if !wasRunning {
            replacement.pollNow()
            // First start with categories enabled is the first enable
            // for default-on users, who may never toggle anything in
            // Settings — ask now (once, and only when undecided).
            // Fire-and-forget: the poll above keeps the baseline
            // current even while the system prompt is unanswered.
            let deliverer = self.deliverer
            Task {
                _ = await NotificationPermissionFlow.ensureAuthorization(deliverer: deliverer)
            }
        }
    }

    public func stop() {
        lock.lock()
        defer { lock.unlock() }
        scheduler?.stop()
        scheduler = nil
        storedActiveCategories = .none
    }

    deinit {
        lock.lock()
        let current = scheduler
        lock.unlock()
        current?.stop()
    }
}
