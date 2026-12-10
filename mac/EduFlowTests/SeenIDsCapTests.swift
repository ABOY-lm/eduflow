import EduFlow
import Foundation
import Testing

/// Seen-message cap and logout reset (issue #22): at most 2000 seen IDs
/// are kept (oldest dropped first, like Android), and logout clears the
/// seen IDs, the notification baselines, the demo flag and the local
/// cache — while the notification toggle prefs (issue #10) survive.
/// Offline throughout: isolated `UserDefaults` suites, a temp-dir cache
/// and the stubbed URL protocol. Serialized because the stub handler
/// is shared state.
@Suite(.serialized)
@MainActor
struct SeenIDsCapTests {

    private static let seenKey = "de.eduflow.seenMessages"
    private static let demoKey = "de.eduflow.demoMode"
    private static let prefsMessagesKey = "de.eduflow.notifications.prefs.messages"
    private static let prefsHomeworkKey = "de.eduflow.notifications.prefs.homework"
    private static let prefsGradesKey = "de.eduflow.notifications.prefs.grades"

    // MARK: - Scaffolding

    private func makeDefaults() -> (defaults: UserDefaults, suite: String) {
        let suite = "de.eduflow.seen.test.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    private func cleanUp(_ defaults: UserDefaults, _ suite: String) {
        defaults.removePersistentDomain(forName: suite)
    }

    private func makeCache() -> (cache: LocalCache, directory: URL) {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("eduflow-seen-cap-\(UUID().uuidString)", isDirectory: true)
        return (LocalCache.isolated(directory), directory)
    }

    private func cleanUpCache(_ directory: URL) {
        try? FileManager.default.removeItem(at: directory)
    }

    private func storedSeen(_ defaults: UserDefaults) -> [Int]? {
        defaults.array(forKey: Self.seenKey) as? [Int]
    }

    private func stubClient() -> APIClient {
        APIClient(
            baseURL: { "http://127.0.0.1:8000/api/v1/" },
            token: { "abc" },
            session: MockURLProtocol.session()
        )
    }

    private func message(id: Int) -> MessageDTO {
        var message = MessageDTO()
        message.id = id
        message.author = "Ms. Berger"
        message.text = "Subject \(id)\nBody \(id)"
        message.type = "sprava"
        message.typeLabel = "Message"
        return message
    }

    // MARK: - Cap

    @Test("Exactly 2000 seen IDs are all kept, in marked order")
    func capKeepsExactly2000() {
        let (defaults, suite) = makeDefaults()
        defer { cleanUp(defaults, suite) }
        let (cache, directory) = makeCache()
        defer { cleanUpCache(directory) }
        let store = TokenStore(defaults: defaults, cache: cache)
        let vm = MessagesViewModel(store: store, defaults: defaults)

        for id in 1...MessagesViewModel.seenCap {
            vm.markSeen(id)
        }

        #expect(MessagesViewModel.seenCap == 2000)
        #expect(vm.seenIds.count == 2000)
        #expect(vm.seenIds.contains(1))
        #expect(vm.seenIds.contains(2000))
        let stored = storedSeen(defaults)
        #expect(stored?.count == 2000)
        #expect(stored?.first == 1)
        #expect(stored?.last == 2000)
    }

    @Test("The 2001st seen ID drops the oldest, which becomes unread again")
    func capDropsOldestAt2001() {
        let (defaults, suite) = makeDefaults()
        defer { cleanUp(defaults, suite) }
        let (cache, directory) = makeCache()
        defer { cleanUpCache(directory) }
        let store = TokenStore(defaults: defaults, cache: cache)
        let vm = MessagesViewModel(store: store, defaults: defaults)

        for id in 1...2001 {
            vm.markSeen(id)
        }

        #expect(vm.seenIds.count == 2000)
        #expect(!vm.seenIds.contains(1), "Oldest seen ID is dropped")
        #expect(vm.seenIds.contains(2))
        #expect(vm.seenIds.contains(2001))
        #expect(vm.isUnread(message(id: 1)))
        #expect(!vm.isUnread(message(id: 2001)))
        #expect(storedSeen(defaults)?.count == 2000)
        #expect(storedSeen(defaults)?.first == 2)
        #expect(storedSeen(defaults)?.last == 2001)

        // Re-marking the dropped ID makes it the most recent again and
        // drops the next-oldest instead.
        vm.markSeen(1)
        #expect(vm.seenIds.count == 2000)
        #expect(vm.seenIds.contains(1))
        #expect(!vm.seenIds.contains(2))
        #expect(storedSeen(defaults)?.first == 3)
        #expect(storedSeen(defaults)?.last == 1)
    }

    @Test("An oversized stored array is trimmed to the last 2000 on load")
    func loadTrimsOversizedStoredArray() {
        let (defaults, suite) = makeDefaults()
        defer { cleanUp(defaults, suite) }
        let (cache, directory) = makeCache()
        defer { cleanUpCache(directory) }
        defaults.set(Array(1...2500), forKey: Self.seenKey)

        let store = TokenStore(defaults: defaults, cache: cache)
        let vm = MessagesViewModel(store: store, defaults: defaults)

        #expect(vm.seenIds.count == 2000)
        #expect(!vm.seenIds.contains(500))
        #expect(vm.seenIds.contains(501))
        #expect(vm.seenIds.contains(2500))
        // The trimmed list is written back, so the store itself is capped.
        #expect(storedSeen(defaults) == Array(501...2500))
    }

    @Test("Mark all as read appends the batch and drops the oldest beyond the cap")
    func markAllReadTrimsToCap() async throws {
        let (defaults, suite) = makeDefaults()
        defer {
            cleanUp(defaults, suite)
            MockURLProtocol.handler = nil
        }
        let (cache, directory) = makeCache()
        defer { cleanUpCache(directory) }
        defaults.set(Array(1...1999), forKey: Self.seenKey)
        MockURLProtocol.handler = { request in
            #expect(request.url?.path.hasSuffix("messages/read") == true)
            let data = #"{"marked":3}"#.data(using: .utf8)!
            let response = HTTPURLResponse(
                url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (data, response)
        }

        let store = TokenStore(defaults: defaults, cache: cache)
        let vm = MessagesViewModel(store: store, client: stubClient(), defaults: defaults)
        vm.items = [message(id: 2000), message(id: 2001), message(id: 2002)]

        await vm.markAllRead(onSessionExpired: {})

        #expect(vm.error == nil)
        #expect(vm.seenIds.count == 2000)
        #expect(!vm.seenIds.contains(1))
        #expect(!vm.seenIds.contains(2))
        #expect(vm.seenIds.contains(3))
        #expect(vm.seenIds.contains(2002))
        #expect(vm.unreadCount == 0)
        let stored = storedSeen(defaults)
        #expect(stored?.count == 2000)
        #expect(stored?.first == 3)
        #expect(stored?.last == 2002)
    }

    // MARK: - Logout reset

    @Test("Logout clears seen IDs, baselines, demo flag and cache, but keeps notification prefs")
    func logoutClearsPerAccountStateButKeepsPrefs() {
        let (defaults, suite) = makeDefaults()
        defer { cleanUp(defaults, suite) }
        let (cache, directory) = makeCache()
        defer { cleanUpCache(directory) }

        let store = TokenStore(defaults: defaults, cache: cache)
        store.startDemo()
        store.setNotificationMessagesEnabled(false)
        store.setNotificationGradesEnabled(false)

        defaults.set([1, 2, 3], forKey: Self.seenKey)
        let baseline = NotificationBaselineStore.isolated(defaults)
        baseline.saveMessageIDs([1])
        baseline.saveHomeworkIDs([2])
        baseline.saveGradeIDs(["g1"])
        cache.store(Data("me-payload".utf8), for: "me")
        cache.store(Data("messages-payload".utf8), for: "messages")
        #expect(cache.count == 2)
        #expect(defaults.bool(forKey: Self.demoKey))

        let vm = MessagesViewModel(store: store, defaults: defaults)
        #expect(vm.seenIds == [1, 2, 3])

        store.clear()

        // Seen IDs, baselines, demo flag and cache of the old account gone.
        #expect(defaults.object(forKey: Self.seenKey) == nil)
        #expect(baseline.messageIDs() == nil)
        #expect(baseline.homeworkIDs() == nil)
        #expect(baseline.gradeIDs() == nil)
        #expect(defaults.object(forKey: Self.demoKey) == nil)
        #expect(!store.isDemo)
        #expect(!store.isLoggedIn)
        #expect(cache.count == 0)
        #expect(cache.load("me") == nil)
        #expect(cache.load("messages") == nil)

        // Regression guard (issue #10): the notification toggles survive.
        #expect(defaults.object(forKey: Self.prefsMessagesKey) != nil)
        #expect(!defaults.bool(forKey: Self.prefsMessagesKey))
        #expect(!defaults.bool(forKey: Self.prefsGradesKey))
        #expect(!store.notificationMessagesEnabled)
        #expect(store.notificationHomeworkEnabled)
        #expect(!store.notificationGradesEnabled)
        #expect(store.notificationCategories == [.homework])

        // A fresh view model (the next login) starts with nothing seen.
        let fresh = MessagesViewModel(store: store, defaults: defaults)
        #expect(fresh.seenIds.isEmpty)
    }

    @Test("A surviving view model reloads the cleared seen state on load and can mark again")
    func survivingViewModelReloadsAfterLogout() async throws {
        let (defaults, suite) = makeDefaults()
        defer {
            cleanUp(defaults, suite)
            MockURLProtocol.handler = nil
        }
        let (cache, directory) = makeCache()
        defer { cleanUpCache(directory) }
        MockURLProtocol.handler = { request in
            let data = #"{"items":[],"total":0,"limit":50,"offset":0}"#.data(using: .utf8)!
            let response = HTTPURLResponse(
                url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (data, response)
        }

        let store = TokenStore(defaults: defaults, cache: cache)
        let vm = MessagesViewModel(store: store, client: stubClient(), defaults: defaults)
        vm.markSeen(10)
        vm.markSeen(20)
        #expect(storedSeen(defaults) == [10, 20])

        store.clear()
        #expect(defaults.object(forKey: Self.seenKey) == nil)
        // The surviving instance still holds the old IDs in memory…
        #expect(vm.seenIds == [10, 20])

        // …until the next load reloads them from the cleared defaults.
        await vm.load(onSessionExpired: {})
        #expect(vm.error == nil)
        #expect(vm.seenIds.isEmpty)

        // Same-session behaviour after the reset: marking works again.
        vm.markSeen(30)
        #expect(vm.seenIds == [30])
        #expect(storedSeen(defaults) == [30])
        #expect(!vm.isUnread(message(id: 30)))
        #expect(vm.isUnread(message(id: 10)))
    }
}
