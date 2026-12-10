import EduFlow
import Foundation
import Testing

/// Tests der Hinweis-Engine (offline, gestubbter Client, kein
/// `UNUserNotificationCenter`, keine echten Hinweise).
///
/// Geprüft wird das Verhalten, das die Abnahme nennt: der erste Lauf
/// legt nur die Baseline an, neue Kennungen lösen genau einen Hinweis
/// je Eintrag aus, und eine abgeschaltete Kategorie meldet nichts.
/// Serialisiert, weil der Stub seinen Handler in einem statischen Feld
/// hält (dieselbe Bauart wie `MockURLProtocol`).
@Suite(.serialized)
struct NotificationTests {

    // MARK: - Gerüst

    private func makeClient() -> APIClient {
        APIClient(
            baseURL: { "http://127.0.0.1:8000/api/v1/" },
            token: { "abc" },
            session: NotificationStubProtocol.session()
        )
    }

    /// Eigene Defaults-Suite je Test (analog `LocalCache.isolated`).
    private func makeBaseline() -> (store: NotificationBaselineStore, defaults: UserDefaults, suite: String) {
        let suite = "de.eduflow.notifications.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (NotificationBaselineStore.isolated(defaults), defaults, suite)
    }

    private func cleanUp(_ defaults: UserDefaults, _ suite: String) {
        defaults.removePersistentDomain(forName: suite)
    }

    /// Antworten je Route; jede Route darf einzeln scheitern.
    private func stub(
        messages: String,
        homework: String,
        grades: String
    ) {
        NotificationStubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("messages") {
                return (messages, 200)
            }
            if path.hasSuffix("homework") {
                return (homework, 200)
            }
            if path.hasSuffix("grades") {
                return (grades, 200)
            }
            return (#"{"error":"nicht gefunden","code":"NOT_FOUND"}"#, 404)
        }
    }

    private let emptyMessages = #"{"items":[],"total":0,"limit":30,"offset":0}"#
    private let emptyHomework = #"{"items":[],"total":0,"limit":30,"offset":0}"#
    private let emptyGrades = #"{"items":[],"total":0,"limit":30,"offset":0}"#

    private func messageJSON(id: Int, author: String = "Ms. Berger", text: String = "Elternabend") -> String {
        #"{"items":[{"id":\#(id),"author":"\#(author)","text":"\#(text)"}],"total":1,"limit":30,"offset":0}"#
    }

    private func homeworkJSON(id: Int, title: String = "Seite 12") -> String {
        #"{"items":[{"id":\#(id),"title":"\#(title)","subject":"Math"}],"total":1,"limit":30,"offset":0}"#
    }

    private func gradeJSON(id: String, subject: String = "Math", display: String = "2") -> String {
        #"{"items":[{"id":"\#(id)","subject":"\#(subject)","grade_display":"\#(display)"}],"total":1,"limit":30,"offset":0}"#
    }

    // MARK: - Erstlauf

    @Test("Erster Lauf speichert nur die Baseline")
    func firstRunStoresBaselineOnly() async throws {
        stub(
            messages: messageJSON(id: 1),
            homework: homeworkJSON(id: 10),
            grades: gradeJSON(id: "g1")
        )
        let (baseline, defaults, suite) = makeBaseline()
        defer { cleanUp(defaults, suite) }
        let recorder = RecordingDeliverer()
        let engine = NotificationEngine(
            client: makeClient(),
            deliverer: recorder,
            baseline: baseline
        )

        let posted = await engine.poll()

        #expect(posted.isEmpty, "Der Erstlauf benachrichtigt nichts")
        #expect(recorder.delivered.isEmpty)
        #expect(baseline.messageIDs() == [1])
        #expect(baseline.homeworkIDs() == [10])
        #expect(baseline.gradeIDs() == ["g1"])

        // Gleiche Daten noch einmal: weiterhin nichts Neues.
        let again = await engine.poll()
        #expect(again.isEmpty)
        #expect(recorder.delivered.isEmpty)
    }

    // MARK: - Neue Kennungen

    @Test("Neue Kennungen lösen je einen Hinweis aus")
    func newIDsNotifyOnceEach() async throws {
        stub(
            messages: messageJSON(id: 1),
            homework: homeworkJSON(id: 10),
            grades: gradeJSON(id: "g1")
        )
        let (baseline, defaults, suite) = makeBaseline()
        defer { cleanUp(defaults, suite) }
        let recorder = RecordingDeliverer()
        let engine = NotificationEngine(
            client: makeClient(),
            deliverer: recorder,
            baseline: baseline
        )
        _ = await engine.poll()

        stub(
            messages: messageJSON(id: 2),
            homework: homeworkJSON(id: 11),
            grades: gradeJSON(id: "g2", display: "1")
        )
        let posted = await engine.poll()

        #expect(posted.count == 3)
        #expect(recorder.delivered.count == 3)
        #expect(Set(recorder.delivered.map(\.id)) == [
            "de.eduflow.notification.message.2",
            "de.eduflow.notification.homework.11",
            "de.eduflow.notification.grade.g2",
        ])
        #expect(recorder.delivered.first(where: { $0.id.hasSuffix("message.2") })?.body == "Elternabend")
        #expect(recorder.delivered.first(where: { $0.id.hasSuffix("homework.11") })?.title
            == NSLocalizedString("notif_new_homework_title", value: "New homework", comment: ""))
        #expect(recorder.delivered.first(where: { $0.id.hasSuffix("grade.g2") })?.body == "Math: 1")

        // Baseline ist fortgeschrieben: derselbe Stand meldet nichts mehr.
        let repeated = await engine.poll()
        #expect(repeated.isEmpty)
        #expect(recorder.delivered.count == 3)
    }

    @Test("Neue Nachricht ohne Absender und Text nutzt neutrale Titel")
    func messageFallbackText() async throws {
        stub(
            messages: emptyMessages,
            homework: emptyHomework,
            grades: emptyGrades
        )
        let (baseline, defaults, suite) = makeBaseline()
        defer { cleanUp(defaults, suite) }
        let recorder = RecordingDeliverer()
        let engine = NotificationEngine(
            client: makeClient(),
            deliverer: recorder,
            baseline: baseline
        )
        _ = await engine.poll()

        stub(
            messages: messageJSON(id: 7, author: "", text: "  "),
            homework: emptyHomework,
            grades: emptyGrades
        )
        _ = await engine.poll()
        let payload = try #require(recorder.delivered.first)
        #expect(payload.title == NSLocalizedString("notif_new_message_title", value: "New message", comment: ""))
        #expect(payload.body == NSLocalizedString(
            "notif_new_message_fallback", value: "You have a new message", comment: ""))
    }

    // MARK: - Kategorien

    @Test("Abgeschaltete Kategorie meldet nichts, Baseline läuft weiter")
    func disabledCategoryStaysQuiet() async throws {
        stub(
            messages: messageJSON(id: 1),
            homework: homeworkJSON(id: 10),
            grades: gradeJSON(id: "g1")
        )
        let (baseline, defaults, suite) = makeBaseline()
        defer { cleanUp(defaults, suite) }
        let recorder = RecordingDeliverer()
        let messagesOnly = NotificationEngine(
            client: makeClient(),
            deliverer: recorder,
            baseline: baseline,
            categories: .messages
        )
        _ = await messagesOnly.poll()

        stub(
            messages: messageJSON(id: 2),
            homework: homeworkJSON(id: 11),
            grades: gradeJSON(id: "g2")
        )
        let posted = await messagesOnly.poll()

        #expect(posted.map(\.id) == ["de.eduflow.notification.message.2"])
        #expect(recorder.delivered.map(\.id) == ["de.eduflow.notification.message.2"])
        // Baseline der stillen Kategorien ist trotzdem aktuell …
        #expect(baseline.homeworkIDs() == [11])
        #expect(baseline.gradeIDs() == ["g2"])

        // … damit ein späteres Einschalten keinen Schwall alter Einträge meldet.
        let all = NotificationEngine(
            client: makeClient(),
            deliverer: recorder,
            baseline: baseline
        )
        let afterEnabling = await all.poll()
        #expect(afterEnabling.isEmpty)
        #expect(recorder.delivered.count == 1)
    }

    // MARK: - Freigabe

    @Test("Ohne Freigabe wird nichts eingereiht, die Baseline aber gepflegt")
    func withoutPermissionNoDelivery() async throws {
        stub(
            messages: messageJSON(id: 1),
            homework: homeworkJSON(id: 10),
            grades: gradeJSON(id: "g1")
        )
        let (baseline, defaults, suite) = makeBaseline()
        defer { cleanUp(defaults, suite) }
        let recorder = RecordingDeliverer(status: .denied)
        let engine = NotificationEngine(
            client: makeClient(),
            deliverer: recorder,
            baseline: baseline
        )

        #expect(await engine.authorizationStatus() == .denied)
        let posted = await engine.poll()
        #expect(posted.isEmpty)
        #expect(recorder.delivered.isEmpty)
        #expect(baseline.messageIDs() == [1])
    }

    @Test("Freigabe-Anfrage geht an den Deliverer durch")
    func permissionRequestIsForwarded() async throws {
        let (baseline, defaults, suite) = makeBaseline()
        defer { cleanUp(defaults, suite) }
        let recorder = RecordingDeliverer(status: .notDetermined)
        let engine = NotificationEngine(
            client: makeClient(),
            deliverer: recorder,
            baseline: baseline
        )
        let granted = await engine.requestAuthorization()
        #expect(!granted)
        #expect(recorder.requestCount == 1)
    }

    // MARK: - Fehler je Kategorie

    @Test("Eine ausgefallene Route stoppt die anderen nicht")
    func failingRouteIsIsolated() async throws {
        NotificationStubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("messages") {
                return (#"{"error":"kaputt","code":"UPSTREAM"}"#, 500)
            }
            if path.hasSuffix("homework") {
                return (self.homeworkJSON(id: 10), 200)
            }
            if path.hasSuffix("grades") {
                return (self.gradeJSON(id: "g1"), 200)
            }
            return (#"{"error":"nicht gefunden","code":"NOT_FOUND"}"#, 404)
        }
        let (baseline, defaults, suite) = makeBaseline()
        defer { cleanUp(defaults, suite) }
        let recorder = RecordingDeliverer()
        let engine = NotificationEngine(
            client: makeClient(),
            deliverer: recorder,
            baseline: baseline
        )
        _ = await engine.poll()

        #expect(baseline.messageIDs() == nil, "Ausgefallene Route behält ihre Baseline")
        #expect(baseline.homeworkIDs() == [10])
        #expect(baseline.gradeIDs() == ["g1"])

        // Nächster Lauf: Nachrichten kommen erstmals an — als Erstlauf
        // still; die anderen melden ihre neue Hausaufgabe.
        NotificationStubProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("messages") {
                return (self.messageJSON(id: 5), 200)
            }
            if path.hasSuffix("homework") {
                return (self.homeworkJSON(id: 11), 200)
            }
            if path.hasSuffix("grades") {
                return (self.gradeJSON(id: "g1"), 200)
            }
            return (#"{"error":"nicht gefunden","code":"NOT_FOUND"}"#, 404)
        }
        let posted = await engine.poll()
        #expect(posted.map(\.id) == ["de.eduflow.notification.homework.11"])
        #expect(baseline.messageIDs() == [5])
    }

    // MARK: - Scheduler

    @Test("Scheduler läuft nur zwischen Start und Stop")
    func schedulerStartStop() async throws {
        let counter = TickCounter()
        let scheduler = NotificationScheduler(interval: 0.02) {
            counter.increment()
        }
        // Nur aktiv, wenn gestartet: ohne Start kein Lauf.
        #expect(!scheduler.isRunning)
        try await Task.sleep(for: .milliseconds(80))
        #expect(counter.value == 0)

        scheduler.start()
        scheduler.start()
        #expect(scheduler.isRunning)

        // Auf den ersten Tick warten (ohne feste Schlafdauer).
        var waited = 0
        while counter.value == 0, waited < 100 {
            try await Task.sleep(for: .milliseconds(20))
            waited += 1
        }
        #expect(counter.value > 0)

        scheduler.stop()
        #expect(!scheduler.isRunning)
        let afterStop = counter.value
        try await Task.sleep(for: .milliseconds(100))
        #expect(counter.value == afterStop, "Nach stop() tickt nichts mehr")
    }

    @Test("Scheduler.pollNow stößt einen Lauf an")
    func schedulerPollNow() async throws {
        let counter = TickCounter()
        let scheduler = NotificationScheduler(interval: NotificationScheduler.defaultInterval) {
            counter.increment()
        }
        #expect(NotificationScheduler.defaultInterval == 15 * 60)
        scheduler.pollNow()
        var waited = 0
        while counter.value == 0, waited < 100 {
            try await Task.sleep(for: .milliseconds(20))
            waited += 1
        }
        #expect(counter.value == 1)
    }
}

/// Sammelt eingereihte Hinweise und merkt sich die Freigabe-Anfragen.
/// Sperre statt Main-Actor, weil die Engine aus beliebigen Tasks ruft.
final class RecordingDeliverer: NotificationDelivering, @unchecked Sendable {
    private let lock = NSLock()
    private var storedStatus: NotificationAuthorization
    private var storedDelivered: [NotificationPayload] = []
    private var storedRequestCount = 0

    init(status: NotificationAuthorization = .authorized) {
        storedStatus = status
    }

    var delivered: [NotificationPayload] {
        lock.lock()
        defer { lock.unlock() }
        return storedDelivered
    }

    var requestCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return storedRequestCount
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
        return storedStatus.allowsDelivery
    }

    func deliver(_ payload: NotificationPayload) async {
        lock.lock()
        defer { lock.unlock() }
        storedDelivered.append(payload)
    }
}

/// Zähler für die Scheduler-Tests.
final class TickCounter: @unchecked Sendable {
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

/// Stub-Protokoll nur für diese Suite: der Handler gilt für den nächsten
/// Request und wird je Test neu gesetzt. Kein geteilter Zustand mit
/// `MockURLProtocol` aus den anderen Suites (die laufen parallel).
final class NotificationStubProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (String, Int))?

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [NotificationStubProtocol.self]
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
