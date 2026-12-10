import EduFlow
import Foundation
import Testing

/// Issue #13: compose body limit (5000) and recipient search by
/// name/role (`kind`)/detail (subjects/class), diacritic-insensitive.
/// Offline only: no network, no `MockURLProtocol` — the view model is
/// exercised through its public state (`recipients`, `search`, `selected`,
/// `body`), mirroring the Android `filterRecipients` tests.
struct ComposeLimitTests {

    @MainActor
    private func recipient(id: String, name: String, kind: String, detail: String) -> RecipientItem {
        var item = RecipientItem()
        item.id = id
        item.name = name
        item.kind = kind
        item.detail = detail
        return item
    }

    /// Same fixtures as the Android recipient-search tests.
    @MainActor
    private func sampleRecipients() -> [RecipientItem] {
        [
            recipient(id: "Teacher7", name: "Ms. Berger", kind: "teacher", detail: "Math, Physics"),
            recipient(id: "Teacher8", name: "Mr. Özdemir", kind: "teacher", detail: "German"),
            recipient(id: "Student9", name: "Lea Example", kind: "student", detail: "8A"),
        ]
    }

    @MainActor
    private func makeViewModel(recipients: [RecipientItem] = []) -> ComposeViewModel {
        let viewModel = ComposeViewModel(store: TokenStore())
        viewModel.recipients = recipients
        return viewModel
    }

    @Test("Compose body limit is 5000 characters")
    @MainActor
    func bodyLimitIs5000() {
        #expect(ComposeViewModel.bodyMaxLength == 5000)
    }

    @Test("canSend needs a recipient and a non-empty body within the limit")
    @MainActor
    func canSendNeedsRecipientAndBody() {
        let viewModel = makeViewModel()
        #expect(!viewModel.canSend)

        viewModel.selected.insert("Teacher7")
        #expect(!viewModel.canSend, "empty body must not send")

        viewModel.body = "   \n"
        #expect(!viewModel.canSend, "whitespace-only body must not send")

        viewModel.body = "Hallo"
        #expect(viewModel.bodyUTF16Count == 5)
        #expect(!viewModel.isBodyOverLimit)
        #expect(viewModel.canSend)

        viewModel.selected.removeAll()
        #expect(!viewModel.canSend, "at least one recipient is required")
    }

    @Test("Body limit boundary: 5000 characters send, 5001 do not")
    @MainActor
    func bodyLimitBoundary() {
        let viewModel = makeViewModel()
        viewModel.selected.insert("Teacher7")

        viewModel.body = String(repeating: "a", count: 4999)
        #expect(viewModel.bodyUTF16Count == 4999)
        #expect(!viewModel.isBodyOverLimit)
        #expect(viewModel.canSend)

        viewModel.body = String(repeating: "a", count: 5000)
        #expect(viewModel.bodyUTF16Count == 5000)
        #expect(!viewModel.isBodyOverLimit)
        #expect(viewModel.canSend)

        viewModel.body = String(repeating: "a", count: 5001)
        #expect(viewModel.bodyUTF16Count == 5001)
        #expect(viewModel.isBodyOverLimit)
        #expect(!viewModel.canSend, "past the limit the send button stays disabled")
    }

    @Test("Body count uses UTF-16 units like the server, Android and web")
    @MainActor
    func bodyCountIsUTF16Count() {
        let viewModel = makeViewModel()
        viewModel.selected.insert("Teacher7")

        // An emoji is one grapheme cluster but two UTF-16 units (surrogate
        // pair): 2500 emoji exactly fill the 5000-unit limit, 2501 exceed it.
        viewModel.body = String(repeating: "😀", count: 2500)
        #expect(viewModel.body.utf16.count == 5000)
        #expect(viewModel.bodyUTF16Count == 5000)
        #expect(!viewModel.isBodyOverLimit)
        #expect(viewModel.canSend)

        viewModel.body = String(repeating: "😀", count: 2501)
        #expect(viewModel.bodyUTF16Count == 5002)
        #expect(viewModel.isBodyOverLimit)
        #expect(!viewModel.canSend)

        // Decomposed "é" (e + combining acute U+0301) is one grapheme
        // cluster but also two UTF-16 units.
        viewModel.body = String(repeating: "e\u{0301}", count: 2500)
        #expect(viewModel.body.utf16.count == 5000)
        #expect(viewModel.bodyUTF16Count == 5000)
        #expect(viewModel.canSend)

        viewModel.body = String(repeating: "e\u{0301}", count: 2501)
        #expect(viewModel.bodyUTF16Count == 5002)
        #expect(!viewModel.canSend)
    }

    @Test("Recipient search still matches the name case-insensitively")
    @MainActor
    func filterMatchesNameCaseInsensitive() {
        let viewModel = makeViewModel(recipients: sampleRecipients())

        viewModel.search = "berger"
        #expect(viewModel.filtered.map(\.name) == ["Ms. Berger"])

        viewModel.search = "BERGER"
        #expect(viewModel.filtered.map(\.name) == ["Ms. Berger"])

        viewModel.search = "lea"
        #expect(viewModel.filtered.map(\.name) == ["Lea Example"])
    }

    @Test("Recipient search matches the role (kind)")
    @MainActor
    func filterMatchesRole() {
        let viewModel = makeViewModel(recipients: sampleRecipients())

        viewModel.search = "teacher"
        #expect(viewModel.filtered.map(\.name) == ["Ms. Berger", "Mr. Özdemir"])

        viewModel.search = "TeAcHeR"
        #expect(viewModel.filtered.count == 2)

        viewModel.search = "student"
        #expect(viewModel.filtered.map(\.name) == ["Lea Example"])
    }

    @Test("Recipient search matches subjects and class in detail")
    @MainActor
    func filterMatchesDetail() {
        let viewModel = makeViewModel(recipients: sampleRecipients())

        viewModel.search = "german"
        #expect(viewModel.filtered.map(\.name) == ["Mr. Özdemir"])

        viewModel.search = "math"
        #expect(viewModel.filtered.map(\.name) == ["Ms. Berger"])

        viewModel.search = "physics"
        #expect(viewModel.filtered.map(\.name) == ["Ms. Berger"])

        viewModel.search = "8a"
        #expect(viewModel.filtered.map(\.name) == ["Lea Example"])

        viewModel.search = "8A"
        #expect(viewModel.filtered.map(\.name) == ["Lea Example"])
    }

    @Test("Recipient search folds diacritics on both sides")
    @MainActor
    func filterIgnoresDiacritics() {
        let viewModel = makeViewModel(recipients: sampleRecipients())

        // Plain needle finds a name/detail carrying diacritics ...
        viewModel.search = "Ozdemir"
        #expect(viewModel.filtered.map(\.name) == ["Mr. Özdemir"])

        // ... and a needle carrying diacritics finds plain text:
        // "gérman" must fold to "german" just like the haystack folds.
        viewModel.search = "gérman"
        #expect(viewModel.filtered.map(\.name) == ["Mr. Özdemir"])

        viewModel.search = "özdemir"
        #expect(viewModel.filtered.map(\.name) == ["Mr. Özdemir"])
    }

    @Test("Recipient search folds diacritics in names and details with accents")
    @MainActor
    func filterIgnoresDiacriticsInAccentedFixtures() {
        let viewModel = makeViewModel(recipients: sampleRecipients() + [
            recipient(id: "Teacher9", name: "Mme Renée", kind: "teacher", detail: "Français"),
        ])

        viewModel.search = "renee"
        #expect(viewModel.filtered.map(\.name) == ["Mme Renée"])

        viewModel.search = "francais"
        #expect(viewModel.filtered.map(\.name) == ["Mme Renée"])

        viewModel.search = "français"
        #expect(viewModel.filtered.map(\.name) == ["Mme Renée"])
    }

    @Test("Blank recipient search keeps all, the needle is trimmed")
    @MainActor
    func filterBlankSearchKeepsAll() {
        let viewModel = makeViewModel(recipients: sampleRecipients())

        viewModel.search = ""
        #expect(viewModel.filtered.count == 3)

        viewModel.search = "   "
        #expect(viewModel.filtered.count == 3)

        viewModel.search = "  berger  "
        #expect(viewModel.filtered.map(\.name) == ["Ms. Berger"])

        viewModel.search = "gibtesnicht"
        #expect(viewModel.filtered.isEmpty)
    }

    @Test("Recipient detail decodes when present and defaults when absent")
    func recipientDetailDecoding() throws {
        let withDetail = #"{"id":"Teacher8","name":"Mr. Özdemir","kind":"teacher","detail":"German"}"#
        let decoded = try JSONDecoder().decode(RecipientItem.self, from: Data(withDetail.utf8))
        #expect(decoded.detail == "German")

        // The real provider may omit `detail` entirely; decoding must stay
        // tolerant and simply default to an empty string.
        let withoutDetail = #"{"id":"Teacher7","name":"Ms. Berger","kind":"teacher"}"#
        let decodedWithout = try JSONDecoder().decode(RecipientItem.self, from: Data(withoutDetail.utf8))
        #expect(decodedWithout.detail == "")
        #expect(decodedWithout.name == "Ms. Berger")
    }
}
