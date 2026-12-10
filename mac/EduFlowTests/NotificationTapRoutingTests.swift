import EduFlow
import Foundation
import Testing

/// Tests for notification tap routing (issue #21): payload `userInfo`
/// composition, the pure category/route mapping, `userInfo` parsing
/// (the logic the `UNUserNotificationCenterDelegate` in the app layer
/// feeds tap responses into), and the apply-once queue that holds a
/// tap until `ContentView` can open its screen. Offline throughout:
/// stub `userInfo` dictionaries and a stubbed URL session — the real
/// `UNUserNotificationCenter` is never prompted or launched.
struct NotificationTapRoutingTests {

    private func userInfo(category: Any, itemID: Any) -> [AnyHashable: Any] {
        [
            NotificationTapUserInfoKeys.category: category,
            NotificationTapUserInfoKeys.itemID: itemID,
        ]
    }

    private func asAnyHashable(_ info: [String: String]) -> [AnyHashable: Any] {
        var result: [AnyHashable: Any] = [:]
        for (key, value) in info {
            result[key] = value
        }
        return result
    }

    // MARK: - Routing table

    @Test("Each category routes to its screen, keeping the item id")
    func routingTable() {
        let cases: [(NotificationTapCategory, String, Route)] = [
            (.messages, "42", .messages),
            (.homework, "11", .homework),
            (.grades, "g2", .grades),
        ]
        for (category, itemID, route) in cases {
            let intent = NotificationTapIntent(category: category, itemID: itemID)
            #expect(intent.route == route, "\(category.rawValue) -> \(route)")
            #expect(intent.itemID == itemID)
            #expect(category.route == route)
        }
        #expect(NotificationTapCategory(rawValue: "messages") == .messages)
        #expect(NotificationTapCategory(rawValue: "homework") == .homework)
        #expect(NotificationTapCategory(rawValue: "grades") == .grades)
        #expect(NotificationTapCategory(rawValue: "message") == nil)
        #expect(NotificationTapCategory(rawValue: "") == nil)
    }

    // MARK: - Payload userInfo composition

    @Test("Payloads carry category and item id in userInfo")
    func payloadUserInfoComposition() {
        let payload = NotificationPayload(
            id: "de.eduflow.notification.message.42",
            title: "Ms. Berger",
            body: "Hello",
            category: .messages,
            itemID: "42"
        )
        #expect(payload.userInfo == [
            NotificationTapUserInfoKeys.category: "messages",
            NotificationTapUserInfoKeys.itemID: "42",
        ])
        // Round trip: the same dictionary the delegate receives parses
        // back to the intent the tap should open.
        #expect(NotificationTapIntent.fromUserInfo(asAnyHashable(payload.userInfo))
            == NotificationTapIntent(category: .messages, itemID: "42"))

        let grade = NotificationPayload(
            id: "de.eduflow.notification.grade.g2",
            title: "New grade",
            body: "Math: 1",
            category: .grades,
            itemID: "g2"
        )
        #expect(grade.userInfo[NotificationTapUserInfoKeys.category] == "grades")
        #expect(grade.userInfo[NotificationTapUserInfoKeys.itemID] == "g2")

        // Legacy payloads without a target item stay valid and carry
        // no tap routing.
        let legacy = NotificationPayload(id: "x", title: "t", body: "b")
        #expect(legacy.category == nil)
        #expect(legacy.itemID == nil)
        #expect(legacy.userInfo.isEmpty)
    }

    // MARK: - Delegate userInfo parsing

    @Test("Valid userInfo parses to the matching intent")
    func userInfoParsing() {
        #expect(NotificationTapIntent.fromUserInfo(userInfo(category: "messages", itemID: "42"))
            == NotificationTapIntent(category: .messages, itemID: "42"))
        #expect(NotificationTapIntent.fromUserInfo(userInfo(category: "homework", itemID: "11"))
            == NotificationTapIntent(category: .homework, itemID: "11"))
        #expect(NotificationTapIntent.fromUserInfo(userInfo(category: "grades", itemID: "g-2_x"))
            == NotificationTapIntent(category: .grades, itemID: "g-2_x"))
        // Whitespace and case in the category value are normalized.
        #expect(NotificationTapIntent.fromUserInfo(userInfo(category: " Messages ", itemID: " 42 "))
            == NotificationTapIntent(category: .messages, itemID: "42"))
    }

    @Test("Malformed userInfo is ignored safely")
    func malformedUserInfoIgnored() {
        let cases: [([AnyHashable: Any], String?, String)] = [
            ([:], nil, "empty userInfo"),
            ([NotificationTapUserInfoKeys.category: "messages"], nil, "missing item id"),
            ([NotificationTapUserInfoKeys.itemID: "42"], nil, "missing category"),
            (userInfo(category: "messages", itemID: ""), nil, "empty item id"),
            (userInfo(category: "messages", itemID: "   "), nil, "blank item id"),
            (userInfo(category: "unknown", itemID: "1"), nil, "unknown category"),
            (userInfo(category: "message", itemID: "1"), nil, "singular category"),
            (userInfo(category: "", itemID: "1"), nil, "empty category"),
            (userInfo(category: 42, itemID: "1"), nil, "numeric category"),
            (userInfo(category: "grades", itemID: 7), nil, "numeric item id"),
            (userInfo(category: ["grades"], itemID: "1"), nil, "array category"),
            (userInfo(category: "grades", itemID: ["g2"]), nil, "array item id"),
            ([:], "de.eduflow.notification.message.", "identifier without item id"),
            ([:], "some.other.identifier", "unrelated identifier"),
            ([:], "", "empty identifier"),
        ]
        for (info, identifier, label) in cases {
            #expect(
                NotificationTapIntent.fromUserInfo(info, requestIdentifier: identifier) == nil,
                "\(label) must not route anywhere"
            )
        }
    }

    @Test("Request identifier is the fallback when userInfo has no target")
    func identifierFallback() {
        #expect(NotificationTapIntent.fromUserInfo(
            [:], requestIdentifier: "de.eduflow.notification.message.42")
            == NotificationTapIntent(category: .messages, itemID: "42"))
        #expect(NotificationTapIntent.fromUserInfo(
            [:], requestIdentifier: "de.eduflow.notification.homework.11")
            == NotificationTapIntent(category: .homework, itemID: "11"))
        #expect(NotificationTapIntent.fromUserInfo(
            [:], requestIdentifier: "de.eduflow.notification.grade.g2")
            == NotificationTapIntent(category: .grades, itemID: "g2"))

        // Valid userInfo wins over the identifier.
        #expect(NotificationTapIntent.fromUserInfo(
            userInfo(category: "homework", itemID: "9"),
            requestIdentifier: "de.eduflow.notification.message.42")
            == NotificationTapIntent(category: .homework, itemID: "9"))
    }

    // MARK: - Queue

    @Test("Queued tap applies exactly once")
    func queueApplyOnce() {
        let coordinator = NotificationTapCoordinator()
        #expect(coordinator.pendingIntent == nil)
        #expect(coordinator.takePendingIntent() == nil)

        let intent = NotificationTapIntent(category: .homework, itemID: "11")
        coordinator.enqueue(intent)
        #expect(coordinator.pendingIntent == intent)

        #expect(coordinator.takePendingIntent() == intent)
        #expect(coordinator.pendingIntent == nil)
        #expect(coordinator.takePendingIntent() == nil, "Second take must not reapply")
    }

    @Test("Latest queued tap wins and exposes its message id")
    func queueLatestWins() {
        let coordinator = NotificationTapCoordinator()
        coordinator.enqueue(NotificationTapIntent(category: .messages, itemID: "42"))
        #expect(coordinator.pendingMessageID == "42")

        coordinator.enqueue(NotificationTapIntent(category: .grades, itemID: "g2"))
        #expect(coordinator.pendingMessageID == nil)
        #expect(coordinator.takePendingIntent()
            == NotificationTapIntent(category: .grades, itemID: "g2"))
        #expect(coordinator.takePendingIntent() == nil)
    }

    @Test("Coordinator enqueues from userInfo and ignores malformed input")
    func coordinatorEnqueuesFromUserInfo() {
        let coordinator = NotificationTapCoordinator()

        #expect(!coordinator.enqueue(userInfo: userInfo(category: "nope", itemID: "1")))
        #expect(coordinator.pendingIntent == nil)

        #expect(coordinator.enqueue(userInfo: userInfo(category: "messages", itemID: "42")))
        #expect(coordinator.pendingIntent
            == NotificationTapIntent(category: .messages, itemID: "42"))
        #expect(coordinator.pendingMessageID == "42")

        // A later malformed tap does not drop the queued valid one.
        #expect(!coordinator.enqueue(userInfo: [:]))
        #expect(coordinator.pendingIntent
            == NotificationTapIntent(category: .messages, itemID: "42"))
    }

    // MARK: - Engine payloads

    @Test("Engine payloads carry their category and item id")
    func enginePayloadsCarryTarget() async throws {
        let suite = "de.eduflow.notifications.tap.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        func stub(messages: String, homework: String, grades: String) {
            TapStubProtocol.handler = { request in
                let path = request.url?.path ?? ""
                if path.hasSuffix("messages") { return (messages, 200) }
                if path.hasSuffix("homework") { return (homework, 200) }
                if path.hasSuffix("grades") { return (grades, 200) }
                return (#"{"error":"not found","code":"NOT_FOUND"}"#, 404)
            }
        }
        func page(_ item: String) -> String {
            #"{"items":[\#(item)],"total":1,"limit":30,"offset":0}"#
        }

        stub(
            messages: page(#"{"id":1,"author":"Ms. Berger","text":"Hello"}"#),
            homework: page(#"{"id":10,"title":"Page 12","subject":"Math"}"#),
            grades: page(#"{"id":"g1","subject":"Math","grade_display":"2"}"#)
        )
        let recorder = TapRecordingDeliverer()
        let engine = NotificationEngine(
            client: APIClient(
                baseURL: { "http://127.0.0.1:8000/api/v1/" },
                token: { "abc" },
                session: TapStubProtocol.session()
            ),
            deliverer: recorder,
            baseline: NotificationBaselineStore.isolated(defaults)
        )
        _ = await engine.poll()

        stub(
            messages: page(#"{"id":2,"author":"Ms. Berger","text":"Hello again"}"#),
            homework: page(#"{"id":11,"title":"Page 13","subject":"Math"}"#),
            grades: page(#"{"id":"g2","subject":"Math","grade_display":"1"}"#)
        )
        let posted = await engine.poll()

        #expect(posted.map(\.category) == [.messages, .homework, .grades])
        #expect(posted.map(\.itemID) == ["2", "11", "g2"])
        #expect(recorder.delivered.map(\.userInfo) == posted.map(\.userInfo))
        for payload in posted {
            let intent = NotificationTapIntent.fromUserInfo(asAnyHashable(payload.userInfo))
            #expect(intent?.category == payload.category)
            #expect(intent?.itemID == payload.itemID)
        }
    }
}

/// Records delivered payloads; always authorized. Own type (not the one
/// in `NotificationTests`) so suites stay independent when run in parallel.
final class TapRecordingDeliverer: NotificationDelivering, @unchecked Sendable {
    private let lock = NSLock()
    private var storedDelivered: [NotificationPayload] = []

    var delivered: [NotificationPayload] {
        lock.lock()
        defer { lock.unlock() }
        return storedDelivered
    }

    func authorizationStatus() async -> NotificationAuthorization { .authorized }

    func requestAuthorization() async -> Bool { true }

    func deliver(_ payload: NotificationPayload) async {
        appendLocked(payload)
    }

    private func appendLocked(_ payload: NotificationPayload) {
        lock.lock()
        defer { lock.unlock() }
        storedDelivered.append(payload)
    }
}

/// Stub protocol with its own static handler (own session per test
/// client), mirroring `NotificationStubProtocol` without sharing state.
final class TapStubProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (String, Int))?

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [TapStubProtocol.self]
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
