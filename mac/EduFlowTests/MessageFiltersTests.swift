import EduFlow
import Foundation
import Testing

/// Filters for the message list (issue #11): unread (locally seen IDs)
/// and with-files (`attachments`), combinable with the sender filter.
/// The type filter stays server-side, so these tests exercise the local
/// `visibleItems` combination on already loaded items — offline, no
/// network except the stubbed mark-read endpoint. Serialized because the
/// stub handler is shared state.
@Suite(.serialized)
@MainActor
struct MessageFiltersTests {

    private static let seenKey = "de.eduflow.seenMessages"

    private func client() -> APIClient {
        APIClient(
            baseURL: { "http://127.0.0.1:8000/api/v1/" },
            token: { "abc" },
            session: MockURLProtocol.session()
        )
    }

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

    private func viewModel(_ items: [MessageDTO], seenIds: Set<Int>, client: APIClient? = nil) -> MessagesViewModel {
        let vm = MessagesViewModel(store: TokenStore(), client: client)
        vm.items = items
        vm.seenIds = seenIds
        vm.total = items.count
        return vm
    }

    /// Restore persisted seen IDs after tests that call the persisting
    /// paths (`markSeen`/`markAllRead`).
    private func restoreSeenDefaults(_ saved: [Int]?) {
        if let saved {
            UserDefaults.standard.set(saved, forKey: Self.seenKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.seenKey)
        }
    }

    @Test("Filters default to off and show every loaded message")
    func filtersDefaultOff() {
        let items = [message(id: 1, attachments: 1), message(id: 2)]
        let vm = viewModel(items, seenIds: [1])
        #expect(!vm.unreadOnly)
        #expect(!vm.withFilesOnly)
        #expect(vm.visibleItems.map(\.id) == [1, 2])
    }

    @Test("Unread filter shows only unseen messages (local seen IDs)")
    func unreadOnlyFiltersBySeenIds() {
        let vm = viewModel(
            [message(id: 1), message(id: 2), message(id: 3)],
            seenIds: [2]
        )
        vm.unreadOnly = true
        #expect(vm.visibleItems.map(\.id) == [1, 3])
        #expect(vm.isUnread(vm.items[0]))
        #expect(!vm.isUnread(vm.items[1]))
        vm.unreadOnly = false
        #expect(vm.visibleItems.map(\.id) == [1, 2, 3])
    }

    @Test("With-files filter shows only messages with attachments")
    func withFilesOnlyFiltersByAttachments() {
        let vm = viewModel(
            [message(id: 1, attachments: 1), message(id: 2), message(id: 3, attachments: 2)],
            seenIds: []
        )
        vm.withFilesOnly = true
        #expect(vm.visibleItems.map(\.id) == [1, 3])
        vm.withFilesOnly = false
        #expect(vm.visibleItems.map(\.id) == [1, 2, 3])
    }

    @Test("Unread and with-files filters combine as an intersection")
    func unreadAndWithFilesCombine() {
        let vm = viewModel(
            [
                message(id: 1, attachments: 1), // unread, with files
                message(id: 2, attachments: 1), // seen, with files
                message(id: 3), // unread, no files
                message(id: 4, attachments: 1), // unread, with files
            ],
            seenIds: [2]
        )
        vm.unreadOnly = true
        vm.withFilesOnly = true
        #expect(vm.visibleItems.map(\.id) == [1, 4])
        vm.withFilesOnly = false
        #expect(vm.visibleItems.map(\.id) == [1, 3, 4])
        vm.unreadOnly = false
        vm.withFilesOnly = true
        #expect(vm.visibleItems.map(\.id) == [1, 2, 4])
    }

    @Test("Sender filter combines with unread and with-files")
    func senderCombinesWithLocalFilters() {
        let vm = viewModel(
            [
                message(id: 1, author: "Ms. Berger", attachments: 1),
                message(id: 2, author: "Mr. Yilmaz", attachments: 1),
                message(id: 3, author: "Ms. Berger", attachments: 1),
                message(id: 4, author: "Ms. Berger"),
            ],
            seenIds: [3]
        )
        vm.sender = "Ms. Berger"
        vm.unreadOnly = true
        vm.withFilesOnly = true
        #expect(vm.visibleItems.map(\.id) == [1])
        vm.withFilesOnly = false
        #expect(vm.visibleItems.map(\.id) == [1, 4])
        vm.sender = ""
        #expect(vm.visibleItems.map(\.id) == [1, 2, 4])
    }

    @Test("Opening a thread (markSeen) drops it from the unread filter")
    func markSeenUpdatesUnreadFilter() {
        let savedSeen = UserDefaults.standard.array(forKey: Self.seenKey) as? [Int]
        defer { restoreSeenDefaults(savedSeen) }

        let vm = viewModel([message(id: 1), message(id: 2)], seenIds: [])
        vm.unreadOnly = true
        #expect(vm.visibleItems.map(\.id) == [1, 2])
        #expect(vm.unreadCount == 2)

        vm.markSeen(1)
        #expect(vm.seenIds.contains(1))
        #expect(!vm.isUnread(vm.items[0]))
        #expect(vm.visibleItems.map(\.id) == [2])
        #expect(vm.unreadCount == 1)

        // Marking again is a no-op and keeps the filtered list stable.
        vm.markSeen(1)
        #expect(vm.visibleItems.map(\.id) == [2])
    }

    @Test("Mark all as read empties the unread-filtered list and marks every loaded item")
    func markAllReadEmptiesUnreadFilter() async throws {
        let savedSeen = UserDefaults.standard.array(forKey: Self.seenKey) as? [Int]
        defer {
            restoreSeenDefaults(savedSeen)
            MockURLProtocol.handler = nil
        }
        MockURLProtocol.handler = { request in
            #expect(request.url?.path.hasSuffix("messages/read") == true)
            #expect(request.httpMethod == "POST")
            let data = #"{"marked":3}"#.data(using: .utf8)!
            let response = HTTPURLResponse(
                url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (data, response)
        }

        let vm = viewModel(
            [
                message(id: 1, attachments: 1),
                message(id: 2), // hidden by with-files, still loaded
                message(id: 3, attachments: 1),
            ],
            seenIds: [3],
            client: client()
        )
        vm.unreadOnly = true
        vm.withFilesOnly = true
        #expect(vm.visibleItems.map(\.id) == [1])

        await vm.markAllRead(onSessionExpired: {})

        #expect(vm.error == nil)
        #expect(vm.markedMessage != nil)
        // The unread-filtered list is empty; `items` itself is untouched.
        #expect(vm.visibleItems.isEmpty)
        #expect(vm.items.map(\.id) == [1, 2, 3])
        // Local seen state matches the server-side "mark all": even the
        // item hidden by the with-files filter counts as read.
        #expect(vm.unreadCount == 0)
        #expect(vm.items.allSatisfy { !vm.isUnread($0) })
        vm.unreadOnly = false
        vm.withFilesOnly = false
        #expect(vm.visibleItems.map(\.id) == [1, 2, 3])
    }

    @Test("Empty state claims all-read only when no page is unloaded")
    func emptyStateAllReadRequiresFullyLoaded() {
        let vm = viewModel([message(id: 1), message(id: 2)], seenIds: [1, 2])
        vm.unreadOnly = true
        #expect(vm.visibleItems.isEmpty)
        #expect(!vm.canLoadMore)
        #expect(vm.emptyStateKind == .allRead)

        // A matching message may still exist on an unloaded page.
        vm.total = 3
        #expect(vm.canLoadMore)
        #expect(vm.emptyStateKind == .generic)

        // Fully loaded again, but an unread message is loaded: no claim.
        vm.total = 2
        vm.seenIds = [1]
        #expect(vm.emptyStateKind == .generic)
    }

    @Test("Empty state claims no-files only when no page is unloaded")
    func emptyStateNoFilesRequiresFullyLoaded() {
        let vm = viewModel([message(id: 1), message(id: 2)], seenIds: [])
        vm.withFilesOnly = true
        #expect(vm.visibleItems.isEmpty)
        #expect(!vm.canLoadMore)
        #expect(vm.emptyStateKind == .noMessagesWithFiles)

        vm.total = 5
        #expect(vm.canLoadMore)
        #expect(vm.emptyStateKind == .generic)

        // Fully loaded, but combined filters stay generic: the empty
        // result is ambiguous (unread with files may exist loaded).
        vm.total = 2
        vm.unreadOnly = true
        vm.seenIds = [1, 2]
        #expect(vm.emptyStateKind == .generic)

        // Nothing loaded at all never claims a specific empty state.
        vm.withFilesOnly = false
        vm.items = []
        vm.total = 0
        #expect(vm.emptyStateKind == .generic)
    }
}
