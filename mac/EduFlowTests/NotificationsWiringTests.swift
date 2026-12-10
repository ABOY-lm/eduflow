import EduFlow
import Foundation
import Testing

/// Tests for the notification wiring (issue #10): toggle persistence,
/// scheduler lifecycle, and the permission flow. Offline throughout —
/// preference suites are isolated `UserDefaults`, the deliverer is a
/// stub (the real `UNUserNotificationCenter` is never prompted), and
/// the engine integration test uses a stubbed URL session.
/// Serialized because the stub protocol keeps its handler statically.
@Suite(.serialized)
struct NotificationsWiringTests {

    // MARK: - Scaffolding

    private func makeDefaults() -> (defaults: UserDefaults, suite: String) {
        let suite = "de.eduflow.notifications.wiring.test.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    private func cleanUp(_ defaults: UserDefaults, _ suite: String) {
        defaults.removePersistentDomain(forName: suite)
    }

    private func waitFor(_ condition: () -> Bool) async throws {
        var waited = 0
        while !condition(), waited < 100 {
            try await Task.sleep(for: .milliseconds(20))
            waited += 1
        }
    }

    // MARK: - Toggle persistence

    @Test("Notification toggles default to on")
    func togglesDefaultToOn() {
        let (defaults, suite) = makeDefaults()
        defer { cleanUp(defaults, suite) }

        let store = TokenStore(defaults: defaults)

        #expect(store.notificationMessagesEnabled)
        #expect(store.notificationHomeworkEnabled)
        #expect(store.notificationGradesEnabled)
        #expect(store.notificationCategories == .all)
        #expect(store.notificationsEnabled)
        // Never touched: the keys stay absent and the default applies.
        #expect(defaults.object(forKey: "de.eduflow.notifications.prefs.messages") == nil)
    }

    @Test("Notification toggles persist locally across TokenStore instances")
    func togglesPersist() {
        let (defaults, suite) = makeDefaults()
        defer { cleanUp(defaults, suite) }

        let store = TokenStore(defaults: defaults)
        store.setNotificationMessagesEnabled(false)
        store.setNotificationGradesEnabled(false)

        #expect(store.notificationCategories == [.homework])
        #expect(defaults.bool(forKey: "de.eduflow.notifications.prefs.messages") == false)
        #expect(defaults.bool(forKey: "de.eduflow.notifications.prefs.grades") == false)
        // Toggle keys must not collide with the baseline IDs keys.
        #expect(defaults.object(forKey: "de.eduflow.notifications.messages") == nil)

        let reloaded = TokenStore(defaults: defaults)
        #expect(!reloaded.notificationMessagesEnabled)
        #expect(reloaded.notificationHomeworkEnabled)
        #expect(!reloaded.notificationGradesEnabled)
        #expect(reloaded.notificationCategories == [.homework])

        reloaded.setNotificationHomeworkEnabled(false)
        #expect(reloaded.notificationCategories == .none)
        #expect(!reloaded.notificationsEnabled)

        let third = TokenStore(defaults: defaults)
        #expect(third.notificationCategories == .none)

        third.setNotificationGradesEnabled(true)
        #expect(third.notificationCategories == [.grades])
        #expect(third.notificationsEnabled)
    }

    // MARK: - Lifecycle decision

    @Test("Scheduler runs only logged in with a category enabled")
    func shouldRunDecision() {
        #expect(!NotificationLifecycle.shouldRun(isLoggedIn: false, categories: .all))
        #expect(!NotificationLifecycle.shouldRun(isLoggedIn: false, categories: .messages))
        #expect(!NotificationLifecycle.shouldRun(isLoggedIn: true, categories: .none))
        #expect(NotificationLifecycle.shouldRun(isLoggedIn: true, categories: .messages))
        #expect(NotificationLifecycle.shouldRun(isLoggedIn: true, categories: .all))
    }

    // MARK: - Scheduler controller

    @Test("Controller starts after login, stops on logout and when fully disabled")
    func controllerLifecycle() async throws {
        let counter = WiringTickCounter()
        let factory = WiringSchedulerFactory(counter: counter)
        let controller = NotificationSchedulerController(
            deliverer: WiringStubDeliverer(status: .authorized)
        ) { categories in
            factory.make(categories: categories)
        }
        defer { controller.stop() }

        // Logged out: nothing is created, nothing polls.
        controller.sync(isLoggedIn: false, categories: .all)
        #expect(factory.makeCount == 0)
        #expect(!controller.isRunning)
        #expect(controller.activeCategories == .none)
        #expect(counter.value == 0)

        // Login: scheduler starts and polls right away (baseline).
        controller.sync(isLoggedIn: true, categories: .all)
        #expect(factory.makeCount == 1)
        #expect(controller.isRunning)
        #expect(controller.activeCategories == .all)
        try await waitFor { counter.value >= 1 }

        // Same state again: no restart.
        controller.sync(isLoggedIn: true, categories: .all)
        #expect(factory.makeCount == 1)
        #expect(controller.isRunning)

        // Category change while running: restarted with the new set,
        // but no immediate poll (next tick delivers).
        let polledBeforeChange = counter.value
        controller.sync(isLoggedIn: true, categories: [.messages])
        #expect(factory.makeCount == 2)
        #expect(controller.isRunning)
        #expect(controller.activeCategories == [.messages])
        try await Task.sleep(for: .milliseconds(80))
        #expect(counter.value == polledBeforeChange)

        // Fully disabled: stopped, no polling.
        controller.sync(isLoggedIn: true, categories: .none)
        #expect(!controller.isRunning)
        #expect(controller.activeCategories == .none)
        #expect(factory.makeCount == 2)

        // Re-enabled: fresh start polls again.
        controller.sync(isLoggedIn: true, categories: [.grades])
        #expect(factory.makeCount == 3)
        #expect(controller.isRunning)
        #expect(controller.activeCategories == [.grades])
        try await waitFor { counter.value > polledBeforeChange }

        // Logout / explicit stop: stopped again.
        controller.stop()
        #expect(!controller.isRunning)
        #expect(controller.activeCategories == .none)
        controller.sync(isLoggedIn: false, categories: .all)
        #expect(!controller.isRunning)
        #expect(factory.makeCount == 3)
    }

    // MARK: - Permission request on first scheduler start

    @Test("First scheduler start requests permission exactly once when not determined")
    func firstStartRequestsPermissionOnce() async throws {
        let counter = WiringTickCounter()
        let factory = WiringSchedulerFactory(counter: counter)
        let deliverer = WiringStubDeliverer(status: .notDetermined, statusAfterRequest: .authorized)
        let controller = NotificationSchedulerController(deliverer: deliverer) { categories in
            factory.make(categories: categories)
        }
        defer { controller.stop() }

        // Constructing the controller alone never prompts.
        try await Task.sleep(for: .milliseconds(50))
        #expect(deliverer.requestCount == 0)

        // Logged out or fully disabled: no scheduler, no request.
        controller.sync(isLoggedIn: false, categories: .all)
        controller.sync(isLoggedIn: true, categories: .none)
        try await Task.sleep(for: .milliseconds(50))
        #expect(deliverer.requestCount == 0)
        #expect(factory.makeCount == 0)

        // First start (login with default-on categories — the path
        // users who never open the toggles take): exactly one
        // request, and the immediate poll is not blocked behind it.
        controller.sync(isLoggedIn: true, categories: .all)
        try await waitFor { deliverer.requestCount == 1 }
        try await waitFor { counter.value >= 1 }
        #expect(factory.makeCount == 1)

        // Same state again, and a category-only change while
        // running: neither asks again.
        controller.sync(isLoggedIn: true, categories: .all)
        controller.sync(isLoggedIn: true, categories: [.messages])
        try await Task.sleep(for: .milliseconds(80))
        #expect(deliverer.requestCount == 1)

        // A fresh start after stop finds the status decided
        // (authorized by the first request) and does not re-ask.
        controller.stop()
        controller.sync(isLoggedIn: true, categories: .all)
        try await Task.sleep(for: .milliseconds(80))
        #expect(deliverer.requestCount == 1)
    }

    @Test("First scheduler start never prompts when permission already decided")
    func firstStartDoesNotPromptWhenDecided() async throws {
        for status in [NotificationAuthorization.authorized, .provisional, .denied] {
            let counter = WiringTickCounter()
            let factory = WiringSchedulerFactory(counter: counter)
            let deliverer = WiringStubDeliverer(status: status)
            let controller = NotificationSchedulerController(deliverer: deliverer) { categories in
                factory.make(categories: categories)
            }

            controller.sync(isLoggedIn: true, categories: .all)
            // The start really happened (immediate poll ran) …
            try await waitFor { counter.value >= 1 }
            #expect(controller.isRunning)
            // … but no prompt was fired through the deliverer.
            try await Task.sleep(for: .milliseconds(50))
            #expect(deliverer.requestCount == 0)
            controller.stop()
        }
    }

    // MARK: - Permission flow

    @Test("First enable asks for permission when not yet determined")
    func permissionRequestedWhenNotDetermined() async {
        let deliverer = WiringStubDeliverer(status: .notDetermined, statusAfterRequest: .authorized)
        let result = await NotificationPermissionFlow.ensureAuthorization(deliverer: deliverer)
        #expect(result == .authorized)
        #expect(deliverer.requestCount == 1)
    }

    @Test("Denied permission is not re-asked and stays denied")
    func permissionDeniedIsNotReasked() async {
        let deliverer = WiringStubDeliverer(status: .notDetermined, statusAfterRequest: .denied)
        let first = await NotificationPermissionFlow.ensureAuthorization(deliverer: deliverer)
        #expect(first == .denied)
        #expect(deliverer.requestCount == 1)

        // A later enable must not prompt again; the UI points to
        // System Settings instead.
        let second = await NotificationPermissionFlow.ensureAuthorization(deliverer: deliverer)
        #expect(second == .denied)
        #expect(deliverer.requestCount == 1)
    }

    @Test("Already decided permission is never re-asked")
    func permissionDecidedIsNotReasked() async {
        for status in [NotificationAuthorization.authorized, .provisional, .denied] {
            let deliverer = WiringStubDeliverer(status: status, statusAfterRequest: .authorized)
            let result = await NotificationPermissionFlow.ensureAuthorization(deliverer: deliverer)
            #expect(result == status)
            #expect(deliverer.requestCount == 0)
        }
    }

    @Test("System Settings URL opens the Notifications pane")
    func systemSettingsURL() {
        #expect(NotificationSystemSettings.notificationsURL.absoluteString
            == "x-apple.systempreferences:com.apple.preference.notifications")
        #expect(NotificationSystemSettings.notificationsURL.scheme == "x-apple.systempreferences")
    }

    // MARK: - Engine integration: categories come from the toggles

    private func makeClient() -> APIClient {
        APIClient(
            baseURL: { "http://127.0.0.1:8000/api/v1/" },
            token: { "abc" },
            session: WiringStubProtocol.session()
        )
    }

    private func stub(messages: String, homework: String, grades: String) {
        WiringStubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("messages") { return (messages, 200) }
            if path.hasSuffix("homework") { return (homework, 200) }
            if path.hasSuffix("grades") { return (grades, 200) }
            return (#"{"error":"not found","code":"NOT_FOUND"}"#, 404)
        }
    }

    @Test("Engine polls only the categories the toggles leave on")
    func engineUsesToggleCategories() async {
        let (prefsDefaults, prefsSuite) = makeDefaults()
        defer { cleanUp(prefsDefaults, prefsSuite) }
        let (baselineDefaults, baselineSuite) = makeDefaults()
        defer { cleanUp(baselineDefaults, baselineSuite) }

        let store = TokenStore(defaults: prefsDefaults)
        store.setNotificationHomeworkEnabled(false)
        store.setNotificationGradesEnabled(false)
        #expect(store.notificationCategories == [.messages])

        func messageJSON(id: Int) -> String {
            #"{"items":[{"id":\#(id),"author":"Ms. Berger","text":"Hello"}],"total":1,"limit":30,"offset":0}"#
        }
        func homeworkJSON(id: Int) -> String {
            #"{"items":[{"id":\#(id),"title":"Page 12","subject":"Math"}],"total":1,"limit":30,"offset":0}"#
        }
        func gradeJSON(id: String) -> String {
            #"{"items":[{"id":"\#(id)","subject":"Math","grade_display":"2"}],"total":1,"limit":30,"offset":0}"#
        }

        stub(messages: messageJSON(id: 1), homework: homeworkJSON(id: 10), grades: gradeJSON(id: "g1"))
        let recorder = WiringStubDeliverer(status: .authorized)
        let engine = NotificationEngine(
            client: makeClient(),
            deliverer: recorder,
            baseline: NotificationBaselineStore.isolated(baselineDefaults),
            categories: store.notificationCategories
        )
        _ = await engine.poll()

        stub(messages: messageJSON(id: 2), homework: homeworkJSON(id: 11), grades: gradeJSON(id: "g2"))
        let posted = await engine.poll()

        #expect(posted.map(\.id) == ["de.eduflow.notification.message.2"])
        #expect(recorder.delivered.map(\.id) == ["de.eduflow.notification.message.2"])

        // Turning everything off stops the lifecycle decision, so
        // ContentView would stop the scheduler instead of polling.
        store.setNotificationMessagesEnabled(false)
        #expect(!NotificationLifecycle.shouldRun(
            isLoggedIn: true, categories: store.notificationCategories))
    }
}

/// Stub deliverer with a scripted status transition on request.
/// Lock-based because the engine may call it from any task.
final class WiringStubDeliverer: NotificationDelivering, @unchecked Sendable {
    private let lock = NSLock()
    private var storedStatus: NotificationAuthorization
    private let statusAfterRequest: NotificationAuthorization?
    private var storedRequestCount = 0
    private var storedDelivered: [NotificationPayload] = []

    init(status: NotificationAuthorization, statusAfterRequest: NotificationAuthorization? = nil) {
        storedStatus = status
        self.statusAfterRequest = statusAfterRequest
    }

    var requestCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return storedRequestCount
    }

    var delivered: [NotificationPayload] {
        lock.lock()
        defer { lock.unlock() }
        return storedDelivered
    }

    func authorizationStatus() async -> NotificationAuthorization {
        lock.lock()
        defer { lock.unlock() }
        return storedStatus
    }

    func requestAuthorization() async -> Bool {
        lock.lock()
        defer { lock.unlock() }
        storedRequestCount += 1
        if let statusAfterRequest {
            storedStatus = statusAfterRequest
        }
        return storedStatus.allowsDelivery
    }

    func deliver(_ payload: NotificationPayload) async {
        lock.lock()
        defer { lock.unlock() }
        storedDelivered.append(payload)
    }
}

/// Records how often the controller (re)created a scheduler and with
/// which categories; the schedulers use a 1-hour interval so only
/// `pollNow()` ticks during the test.
final class WiringSchedulerFactory: @unchecked Sendable {
    private let lock = NSLock()
    private let counter: WiringTickCounter
    private var storedCategories: [NotificationCategories] = []

    init(counter: WiringTickCounter) {
        self.counter = counter
    }

    var makeCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return storedCategories.count
    }

    func make(categories: NotificationCategories) -> NotificationScheduler {
        lock.lock()
        storedCategories.append(categories)
        lock.unlock()
        let counter = self.counter
        return NotificationScheduler(interval: 3600) {
            counter.increment()
        }
    }
}

/// Poll counter for the controller tests.
final class WiringTickCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func increment() {
        lock.lock()
        defer { lock.unlock() }
        stored += 1
    }
}

/// Stub protocol for the engine integration test (own handler, so no
/// shared static state with `NotificationTests`).
final class WiringStubProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (String, Int))?

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [WiringStubProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (body, status) = try handler(request)
            let response = HTTPURLResponse(
                url: url,
                statusCode: status,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
