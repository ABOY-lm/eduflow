import EduFlow
import Foundation
import Testing

/// Parity-coverage tests for issue #25: the gaps left by the feature
/// suites. `NotificationTests` covers the engine with `.messages`-only
/// toggles and `NotificationsWiringTests` covers toggle persistence;
/// `MessageFiltersTests` covers the unread/with-files switches with an
/// exact sender name; `ServerURLNormalizationTests` covers
/// normalization but asserts idempotence only for the HTTP default.
/// This file adds, offline throughout (stubbed URL session, isolated
/// `UserDefaults`):
///
/// - the notification engine for *every* category subset, including
///   homework-only, grades-only, mixed pairs and `.none` — delivery
///   only for enabled categories, baselines advancing for disabled
///   ones, and no replay flood when everything is re-enabled;
/// - the sender filter's trimming/case handling and its exact-match
///   (not substring) semantics, plus filters on an empty list;
/// - server-URL normalization idempotence for the HTTPS forms
///   (`normalize(normalize(x)) == normalize(x)`). Sub-paths after
///   `/api/v1` are excluded on purpose: they are currently *not* a
///   fixed point (normalizing `http://host:3000/api/v1/custom/`
///   prepends `/api/v1/` again) — a production finding reported
///   with issue #25, not fixed here (tests only).
///
/// Serialized because the stub protocol keeps its handler statically.
@Suite(.serialized)
struct ParityNotificationTests {

    private func makeClient() -> APIClient {
        APIClient(
            baseURL: { "http://127.0.0.1:8000/api/v1/" },
            token: { "abc" },
            session: ParityStubProtocol.session()
        )
    }

    private func stub(messages: String, homework: String, grades: String) {
        ParityStubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("messages") { return (messages, 200) }
            if path.hasSuffix("homework") { return (homework, 200) }
            if path.hasSuffix("grades") { return (grades, 200) }
            return (#"{"error":"not found","code":"NOT_FOUND"}"#, 404)
        }
    }

    private func messageJSON(id: Int) -> String {
        #"{"items":[{"id":\#(id),"author":"Ms. Berger","text":"Hello"}],"total":1,"limit":30,"offset":0}"#
    }

    private func homeworkJSON(id: Int) -> String {
        #"{"items":[{"id":\#(id),"title":"Page 12","subject":"Math"}],"total":1,"limit":30,"offset":0}"#
    }

    private func gradeJSON(id: String) -> String {
        #"{"items":[{"id":"\#(id)","subject":"Math","grade_display":"2"}],"total":1,"limit":30,"offset":0}"#
    }

    @Test("Engine delivers only enabled categories for every subset, baselines always advance")
    func engineCategorySubsets() async {
        let subsets: [(name: String, categories: NotificationCategories)] = [
            ("all", .all),
            ("none", .none),
            ("messages only", .messages),
            ("homework only", .homework),
            ("grades only", .grades),
            ("messages+homework", [.messages, .homework]),
            ("messages+grades", [.messages, .grades]),
            ("homework+grades", [.homework, .grades]),
        ]

        for (name, categories) in subsets {
            let suite = "de.eduflow.parity.notifications.test.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: suite)!
            let baseline = NotificationBaselineStore.isolated(defaults)
            let recorder = ParityRecordingDeliverer()

            // First poll stores the baseline only, whatever is enabled.
            stub(messages: messageJSON(id: 1), homework: homeworkJSON(id: 10), grades: gradeJSON(id: "g1"))
            let engine = NotificationEngine(
                client: makeClient(),
                deliverer: recorder,
                baseline: baseline,
                categories: categories
            )
            let first = await engine.poll()
            #expect(first.isEmpty, "\(name): first poll must not notify")
            #expect(recorder.delivered.isEmpty, "\(name): first poll must not deliver")

            // Second poll with one new item per category: exactly the
            // enabled categories deliver, in poll order.
            stub(messages: messageJSON(id: 2), homework: homeworkJSON(id: 11), grades: gradeJSON(id: "g2"))
            let posted = await engine.poll()
            var expected: [String] = []
            if categories.contains(.messages) { expected.append("de.eduflow.notification.message.2") }
            if categories.contains(.homework) { expected.append("de.eduflow.notification.homework.11") }
            if categories.contains(.grades) { expected.append("de.eduflow.notification.grade.g2") }
            #expect(posted.map(\.id) == expected, "\(name): only enabled categories notify")
            #expect(recorder.delivered.map(\.id) == expected, "\(name): only enabled categories are delivered")

            // Baselines advance for every category, enabled or not, so
            // disabled-period items never surface later.
            #expect(baseline.messageIDs() == [2], "\(name): message baseline advanced")
            #expect(baseline.homeworkIDs() == [11], "\(name): homework baseline advanced")
            #expect(baseline.gradeIDs() == ["g2"], "\(name): grade baseline advanced")

            // Re-enabling everything afterwards replays nothing.
            let all = NotificationEngine(
                client: makeClient(),
                deliverer: recorder,
                baseline: baseline,
                categories: .all
            )
            let afterEnabling = await all.poll()
            #expect(afterEnabling.isEmpty, "\(name): re-enabling must not replay skipped items")
            #expect(recorder.delivered.map(\.id) == expected, "\(name): no extra deliveries after re-enabling")

            defaults.removePersistentDomain(forName: suite)
        }
    }
}

/// Records delivered payloads; always authorized. Own type (like
/// `TapRecordingDeliverer`) so this suite shares no state with the
/// notification suites running in parallel.
final class ParityRecordingDeliverer: NotificationDelivering, @unchecked Sendable {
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
final class ParityStubProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (String, Int))?

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ParityStubProtocol.self]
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

/// Filter/URL parity gaps (issue #25) not covered by
/// `MessageFiltersTests` / `ServerURLNormalizationTests`: sender
/// trimming and case, exact-match sender semantics, filters on an
/// empty list, and normalization idempotence beyond the HTTP default.
/// Pure logic on already loaded items — no network, no persistence
/// (the seen IDs are set directly, as in `MessageFiltersTests`, and
/// nothing here calls the persisting `markSeen`/`markAllRead` paths).
@Suite(.serialized)
@MainActor
struct ParityFilterURLTests {

    private func message(id: Int, author: String = "Ms. Berger", attachments: Int = 0) -> MessageDTO {
        var message = MessageDTO()
        message.id = id
        message.author = author
        message.text = "Subject \(id)\nBody \(id)"
        message.type = "sprava"
        message.typeLabel = "Message"
        message.attachments = (0..<attachments).map { index in
            var attachment = MessageAttachment()
            attachment.name = "file-\(index).pdf"
            attachment.url = "https://example.invalid/file-\(index).pdf"
            return attachment
        }
        return message
    }

    private func viewModel(_ items: [MessageDTO], seenIds: Set<Int>) -> MessagesViewModel {
        let vm = MessagesViewModel(store: TokenStore(), client: nil)
        vm.items = items
        vm.seenIds = seenIds
        vm.total = items.count
        return vm
    }

    @Test("Sender filter trims whitespace and ignores case, still stacking with local filters")
    func senderFilterTrimsAndIgnoresCase() {
        let vm = viewModel(
            [
                message(id: 1, author: "Ms. Berger", attachments: 1),
                message(id: 2, author: "Mr. Yilmaz", attachments: 1),
                message(id: 3, author: "ms. berger"),
            ],
            seenIds: [1]
        )

        // Surrounding whitespace and different case still match the
        // full author name (trimmed, case-insensitive comparison).
        vm.sender = "  MS. BERGER  "
        #expect(vm.visibleItems.map(\.id) == [1, 3])

        // The local filters stack on top of the tolerant sender match:
        // 1 is seen, 3 has no files, so the intersection is empty.
        vm.unreadOnly = true
        vm.withFilesOnly = true
        #expect(vm.visibleItems.isEmpty)
        vm.withFilesOnly = false
        #expect(vm.visibleItems.map(\.id) == [3])
    }

    @Test("Sender filter is an exact author match, not a substring search")
    func senderFilterIsExactMatch() {
        let vm = viewModel(
            [
                message(id: 1, author: "Ms. Berger"),
                message(id: 2, author: "Berger"),
            ],
            seenIds: []
        )

        // A partial name matches nobody through `visibleItems`; the
        // substring path is the separate server/live search
        // (`matchesLocal`), not the sender chip filter, whose values
        // are full author names.
        vm.sender = "Berger"
        #expect(vm.visibleItems.map(\.id) == [2])
        vm.sender = "Ms. Berger"
        #expect(vm.visibleItems.map(\.id) == [1])
    }

    @Test("Local filters on an empty list stay empty and generic")
    func filtersOnEmptyListStayGeneric() {
        let vm = viewModel([], seenIds: [])
        vm.sender = "Ms. Berger"
        vm.unreadOnly = true
        vm.withFilesOnly = true

        #expect(vm.visibleItems.isEmpty)
        #expect(vm.emptyStateKind == .generic)
    }

    @Test("Normalised server URLs are idempotent, https forms included")
    func normalizedURLIsIdempotent() {
        // Sub-path forms (`http://host:3000/custom` ->
        // `.../api/v1/custom/`) are deliberately not in this list:
        // re-normalizing their output prepends `/api/v1/` again
        // because only a *trailing* `/api/v1` is stripped. Measured
        // during the #25 audit and reported as a production finding;
        // first-pass sub-path handling stays covered by
        // `ServerURLNormalizationTests.normalizeKeepsSubPath`.
        let inputs = [
            "https://server/",
            "https://server:443/api/v1/",
            "https://eduflow.example/api/v1/",
            "192.168.1.5:3100",
            "192.168.1.5",
            "[::1]:3100",
            TokenStore.defaultBaseURL,
        ]
        for input in inputs {
            let once = TokenStore.normalizeBaseURL(input)
            #expect(TokenStore.normalizeBaseURL(once) == once, "\(input) -> \(once) must be a fixed point")
            #expect(TokenStore.validatedBaseURL(once) == once, "\(input) -> \(once) must validate unchanged")
        }
        // The explicit-default-port HTTPS form is its own normal form.
        #expect(TokenStore.normalizeBaseURL("https://server:443/api/v1/")
            == "https://server:443/api/v1/")
    }
}
