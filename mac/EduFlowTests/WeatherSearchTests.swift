import EduFlow
import Foundation
import Testing

/// Weather city search tests (offline, stub URL protocol / fake searches).
///
/// Covers the `/wetter/suche` parsing for both provider shapes (real:
/// name/state/country/label/query; fake: name/country/lat/lon), the
/// no-request short-query rule, error propagation, and the controller's
/// 250 ms debounce coalescing, cancellation and stale-result guard.
/// Serialized: the stub handler is shared state.
@Suite(.serialized)
struct WeatherSearchTests {

    private func client() -> APIClient {
        APIClient(
            baseURL: { "http://127.0.0.1:8000/api/v1/" },
            token: { "abc" },
            session: MockURLProtocol.session()
        )
    }

    private func stub(status: Int, body: String) {
        MockURLProtocol.handler = { request in
            let data = body.data(using: .utf8)!
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            return (data, response)
        }
    }

    private func suggestion(name: String, query: String) -> WetterCitySuggestion {
        WetterCitySuggestion(name: name, query: query)
    }

    @MainActor
    private func waitUntil(
        _ condition: @MainActor () -> Bool,
        timeoutMilliseconds: Int = 2000
    ) async throws {
        for _ in 0..<(timeoutMilliseconds / 5) {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("Timed out waiting for condition")
    }

    // MARK: - Repository (URL stubs)

    @Test("Search parses the real provider shape and sends q")
    func parsesRealProviderShape() async throws {
        MockURLProtocol.handler = { request in
            let url = try #require(request.url)
            #expect(url.path.hasSuffix("wetter/suche"))
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer abc")
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            #expect(query.first(where: { $0.name == "q" })?.value == "ber")
            let data = #"{"items":[{"name":"Berlin","state":"","country":"DE","label":"Berlin · DE","query":"Berlin, DE"},{"name":"Berlin","state":"Berlin","country":"DE","label":"Berlin · DE","query":"Berlin, DE"}]}"#
                .data(using: .utf8)!
            let response = HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: nil,
                headerFields: ["Content-Type": "application/json"])!
            return (data, response)
        }
        let items = try await MetaRepository(client: client()).searchCities(query: "  ber  ")
        #expect(items.count == 2)
        #expect(items[0].name == "Berlin")
        #expect(items[0].country == "DE")
        #expect(items[0].saveQuery == "Berlin, DE")
        #expect(items[0].region == "DE")
        #expect(items[0].suggestionLabel == "Berlin · DE")
        #expect(items[1].region == "Berlin, DE")
        #expect(items[1].saveQuery == "Berlin, DE")
    }

    @Test("Search parses the fake provider shape (lat/lon, no query)")
    func parsesDemoProviderShape() async throws {
        stub(status: 200, body: #"{"items":[{"name":"München","country":"DE","lat":48.14,"lon":11.58}]}"#)
        let items = try await MetaRepository(client: client()).searchCities(query: "mün")
        #expect(items.count == 1)
        #expect(items[0].displayName == "München")
        #expect(items[0].region == "DE")
        #expect(items[0].saveQuery == "München, DE")
        #expect(items[0].lat == 48.14)
        #expect(items[0].lon == 11.58)
    }

    @Test("Short queries return no results without a request")
    func shortQuerySkipsRequest() async throws {
        let recorder = QueryRecorder()
        MockURLProtocol.handler = { _ in
            recorder.record("called")
            let data = #"{"items":[{"name":"Berlin","country":"DE"}]}"#.data(using: .utf8)!
            let response = HTTPURLResponse(
                url: URL(string: "http://127.0.0.1/wetter/suche")!,
                statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (data, response)
        }
        let repo = MetaRepository(client: client())
        #expect(try await repo.searchCities(query: " b ").isEmpty)
        #expect(try await repo.searchCities(query: "").isEmpty)
        #expect(try await repo.searchCities(query: "   ").isEmpty)
        #expect(recorder.recorded.isEmpty)
        #expect(MetaRepository.normalizedSearchQuery("  berlin  ") == "berlin")
        #expect(MetaRepository.normalizedSearchQuery(String(repeating: "a", count: 150)).count == 100)
    }

    @Test("Empty result list stays empty")
    func emptyResults() async throws {
        stub(status: 200, body: #"{"items":[]}"#)
        let items = try await MetaRepository(client: client()).searchCities(query: "zzzz")
        #expect(items.isEmpty)
    }

    @Test("Search errors propagate with their code")
    func errorsPropagate() async throws {
        stub(status: 503, body: #"{"error":"No API key.","code":"CONFIG_MISSING"}"#)
        do {
            _ = try await MetaRepository(client: client()).searchCities(query: "berlin")
            Issue.record("Fehler erwartet")
        } catch let error as APIError {
            #expect(error.code == "CONFIG_MISSING")
            #expect(error.httpStatus == 503)
        }
        stub(status: 502, body: #"{"error":"Search unavailable.","code":"UPSTREAM"}"#)
        do {
            _ = try await MetaRepository(client: client()).searchCities(query: "berlin")
            Issue.record("Fehler erwartet")
        } catch let error as APIError {
            #expect(error.code == "UPSTREAM")
        }
    }

    // MARK: - DTO fallbacks

    @Test("saveQuery deduplicates like the server and prefers the server query")
    func saveQueryFallbacks() throws {
        let deduped = try APIClient.decode(
            WetterCitySearchResponse.self,
            from: Data(#"{"items":[{"name":"Berlin","state":"berlin","country":"DE"}]}"#.utf8)
        ).items?[0]
        #expect(deduped?.saveQuery == "Berlin, DE")
        #expect(deduped?.region == "berlin, DE")

        let serverQuery = try APIClient.decode(
            WetterCitySearchResponse.self,
            from: Data(#"{"items":[{"name":"Wien","country":"AT","query":"  Wien, AT  "}]}"#.utf8)
        ).items?[0]
        #expect(serverQuery?.saveQuery == "Wien, AT")

        let labelOnly = try APIClient.decode(
            WetterCitySearchResponse.self,
            from: Data(#"{"items":[{"name":"Wien","label":"Wien · AT"}]}"#.utf8)
        ).items?[0]
        #expect(labelOnly?.region == "AT")
        #expect(labelOnly?.saveQuery == "Wien")

        let empty = try APIClient.decode(
            WetterCitySearchResponse.self,
            from: Data(#"{"items":[{}]}"#.utf8)
        ).items?[0]
        #expect(empty?.saveQuery == "")
        #expect(empty?.displayName == "")
    }

    // MARK: - Controller (debounce / cancellation, fake searches)

    @Test("Default debounce is 250 ms, minimum query length is 2")
    func debounceDefaults() {
        #expect(WeatherCitySearchController.debounce == .milliseconds(250))
        #expect(WeatherCitySearchController.minimumQueryLength == 2)
    }

    @Test("Rapid typing coalesces into one search for the last query")
    @MainActor
    func debounceCoalesces() async throws {
        let recorder = QueryRecorder()
        let controller = WeatherCitySearchController(debounce: .milliseconds(30)) { query in
            recorder.record(query)
            return [self.suggestion(name: "Berlin", query: "Berlin, DE")]
        }
        controller.queryChanged("be")
        controller.queryChanged("ber")
        controller.queryChanged("berl")
        try await waitUntil { controller.searchCompleted && controller.suggestions.count == 1 }
        try await Task.sleep(for: .milliseconds(100))
        #expect(recorder.recorded == ["berl"])
        #expect(controller.suggestions.first?.saveQuery == "Berlin, DE")
        #expect(controller.errorMessage == nil)
        #expect(!controller.isSearching)
    }

    @Test("Short input clears results without another search")
    @MainActor
    func shortInputClears() async throws {
        let recorder = QueryRecorder()
        let controller = WeatherCitySearchController(debounce: .milliseconds(20)) { query in
            recorder.record(query)
            return [self.suggestion(name: "Berlin", query: "Berlin, DE")]
        }
        controller.queryChanged("berlin")
        try await waitUntil { controller.suggestions.count == 1 }
        controller.queryChanged("b")
        #expect(controller.suggestions.isEmpty)
        #expect(!controller.searchCompleted)
        try await Task.sleep(for: .milliseconds(80))
        #expect(recorder.recorded == ["berlin"])
    }

    @Test("Search errors are surfaced as a message, not thrown")
    @MainActor
    func errorSurfaced() async throws {
        let controller = WeatherCitySearchController(debounce: .milliseconds(20)) { _ in
            throw APIError(code: "UPSTREAM", message: "boom", httpStatus: 502)
        }
        controller.queryChanged("berlin")
        try await waitUntil { controller.searchCompleted }
        #expect(controller.errorMessage == "boom")
        #expect(controller.suggestions.isEmpty)
        #expect(!controller.isSearching)
    }

    @Test("Expired session escalates to the callback instead of an inline error")
    @MainActor
    func sessionExpiredEscalates() async throws {
        let recorder = QueryRecorder()
        let controller = WeatherCitySearchController(
            debounce: .milliseconds(20),
            search: { _ in
                throw APIError(code: "TOKEN_EXPIRED", message: "expired", httpStatus: 401)
            },
            isLoggedIn: { true },
            onSessionExpired: { recorder.record("expired") }
        )
        controller.queryChanged("berlin")
        try await waitUntil { recorder.recorded == ["expired"] }
        #expect(controller.errorMessage == nil)
        #expect(controller.suggestions.isEmpty)
        #expect(!controller.isSearching)
        #expect(!controller.searchCompleted)
    }

    @Test("Non-auth errors stay inline and do not fire the callback")
    @MainActor
    func nonAuthErrorStaysInline() async throws {
        let recorder = QueryRecorder()
        let controller = WeatherCitySearchController(
            debounce: .milliseconds(20),
            search: { _ in
                throw APIError(code: "UPSTREAM", message: "boom", httpStatus: 502)
            },
            isLoggedIn: { true },
            onSessionExpired: { recorder.record("expired") }
        )
        controller.queryChanged("berlin")
        try await waitUntil { controller.errorMessage == "boom" }
        #expect(recorder.recorded.isEmpty)
        #expect(controller.suggestions.isEmpty)
        #expect(controller.searchCompleted)
    }

    @Test("Selecting returns the save query, clears results and cancels pending searches")
    @MainActor
    func selectCancelsAndReturnsQuery() async throws {
        let recorder = QueryRecorder()
        let picked = self.suggestion(name: "Berlin", query: "Berlin, DE")
        let controller = WeatherCitySearchController(debounce: .milliseconds(20)) { query in
            recorder.record(query)
            return [picked]
        }
        controller.queryChanged("berlin")
        try await waitUntil { controller.suggestions.count == 1 }
        #expect(controller.select(picked) == "Berlin, DE")
        #expect(controller.suggestions.isEmpty)
        #expect(!controller.isSearching)
        #expect(!controller.searchCompleted)

        // Selecting during the debounce window prevents the search entirely.
        let pending = WeatherCitySearchController(debounce: .milliseconds(30)) { query in
            recorder.record(query)
            return [picked]
        }
        pending.queryChanged("berlin")
        _ = pending.select(picked)
        try await Task.sleep(for: .milliseconds(100))
        #expect(recorder.recorded == ["berlin"])
    }

    @Test("A late result for a superseded query is discarded")
    @MainActor
    func staleResultDiscarded() async throws {
        let stale = self.suggestion(name: "Stale", query: "Stale, DE")
        let fresh = self.suggestion(name: "Fresh", query: "Fresh, DE")
        let controller = WeatherCitySearchController(debounce: .milliseconds(20)) { query in
            if query == "aaa" {
                // Swallow cancellation so the result really arrives late;
                // the generation guard must still drop it.
                try? await Task.sleep(for: .milliseconds(150))
                return [stale]
            }
            return [fresh]
        }
        controller.queryChanged("aaa")
        try await waitUntil { controller.isSearching }
        controller.queryChanged("aab")
        try await waitUntil { controller.suggestions.first?.saveQuery == "Fresh, DE" }
        try await Task.sleep(for: .milliseconds(250))
        #expect(controller.suggestions == [fresh])
        #expect(controller.searchCompleted)
    }

    @Test("Cancelling during the debounce window prevents the search")
    @MainActor
    func cancelDuringDebounce() async throws {
        let recorder = QueryRecorder()
        let controller = WeatherCitySearchController(debounce: .milliseconds(30)) { query in
            recorder.record(query)
            return [self.suggestion(name: "Berlin", query: "Berlin, DE")]
        }
        controller.queryChanged("berlin")
        controller.cancel()
        try await Task.sleep(for: .milliseconds(100))
        #expect(recorder.recorded.isEmpty)
        #expect(controller.suggestions.isEmpty)
        #expect(!controller.isSearching)
    }
}

/// Thread-safe record of search queries made by fake searches / stubs.
private final class QueryRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String] = []

    func record(_ value: String) {
        lock.lock()
        values.append(value)
        lock.unlock()
    }

    var recorded: [String] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}
