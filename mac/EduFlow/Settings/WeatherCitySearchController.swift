import Foundation

/// Debounced weather-city search for the settings weather field.
///
/// Mirrors Android (`SettingsViewModel.searchWeatherCities`): 250 ms
/// debounce, minimum 2 characters, the previous job is cancelled on every
/// new input and late results for a superseded query are discarded (task
/// cancellation plus a generation counter). Errors only set
/// `errorMessage` — the rest of the settings screen stays usable and a
/// manually typed city can still be saved. Session errors
/// (`needsReLogin`) escalate via `onSessionExpired` instead, like the
/// sibling view models: back to login, no inline error.
@MainActor
@Observable
public final class WeatherCitySearchController {
    /// Wait after the last keystroke before searching.
    public static let debounce: Duration = .milliseconds(250)
    /// Queries shorter than this never reach the server (server parity).
    public static let minimumQueryLength = 2

    public private(set) var suggestions: [WetterCitySuggestion] = []
    public private(set) var isSearching = false
    /// A search for the current input finished (successfully or not).
    public private(set) var searchCompleted = false
    public private(set) var errorMessage: String?

    /// Debounce used by this instance (tests pass a shorter value).
    public let debounceDuration: Duration

    private let search: (String) async throws -> [WetterCitySuggestion]
    /// Logged-in check for the session-expiry decision (live store value).
    private let isLoggedIn: () -> Bool
    /// Fired when a search fails with a session error that forces logout.
    private let onSessionExpired: () -> Void
    private var task: Task<Void, Never>?
    private var generation = 0

    public init(
        debounce: Duration = .milliseconds(250),
        search: @escaping (String) async throws -> [WetterCitySuggestion],
        isLoggedIn: @escaping () -> Bool = { true },
        onSessionExpired: @escaping () -> Void = {}
    ) {
        self.debounceDuration = debounce
        self.search = search
        self.isLoggedIn = isLoggedIn
        self.onSessionExpired = onSessionExpired
    }

    /// Search backed by `MetaRepository` over the shared API client.
    public init(
        client: APIClient,
        debounce: Duration = .milliseconds(250),
        isLoggedIn: @escaping () -> Bool = { true },
        onSessionExpired: @escaping () -> Void = {}
    ) {
        self.debounceDuration = debounce
        self.search = { query in
            try await MetaRepository(client: client).searchCities(query: query)
        }
        self.isLoggedIn = isLoggedIn
        self.onSessionExpired = onSessionExpired
    }

    /// Report a new field value. Cancels any pending/in-flight search;
    /// inputs below the minimum length clear the results without a request.
    public func queryChanged(_ rawQuery: String) {
        task?.cancel()
        generation += 1
        let generation = generation
        let query = MetaRepository.normalizedSearchQuery(rawQuery)
        suggestions = []
        errorMessage = nil
        searchCompleted = false
        isSearching = false
        guard query.count >= Self.minimumQueryLength else {
            task = nil
            return
        }
        let debounce = debounceDuration
        task = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: debounce)
            } catch {
                return
            }
            guard let self, generation == self.generation, !Task.isCancelled else { return }
            isSearching = true
            do {
                let results = try await search(query)
                guard generation == self.generation, !Task.isCancelled else { return }
                suggestions = results.filter { !$0.saveQuery.isEmpty }
                isSearching = false
                searchCompleted = true
            } catch is CancellationError {
                return
            } catch let apiError as APIError {
                guard generation == self.generation, !Task.isCancelled else { return }
                if SessionRecovery.forceLogout(error: apiError, isLoggedIn: isLoggedIn()) {
                    // Session expired: same handling as the sibling view
                    // models (clear + back to login), no inline error.
                    suggestions = []
                    isSearching = false
                    searchCompleted = false
                    errorMessage = nil
                    onSessionExpired()
                    return
                }
                suggestions = []
                isSearching = false
                searchCompleted = true
                errorMessage = apiError.message
            } catch {
                guard generation == self.generation, !Task.isCancelled else { return }
                suggestions = []
                isSearching = false
                searchCompleted = true
                errorMessage = APIError.englishFallback(for: ErrorCodes.upstream)
            }
        }
    }

    /// Pick a suggestion: cancels the search and returns the value to
    /// store as `wetter_city` (via the existing settings save flow).
    @discardableResult
    public func select(_ suggestion: WetterCitySuggestion) -> String {
        let query = suggestion.saveQuery
        cancel()
        return query
    }

    /// Cancel any pending/in-flight search and clear all results.
    public func cancel() {
        task?.cancel()
        task = nil
        generation += 1
        suggestions = []
        isSearching = false
        searchCompleted = false
        errorMessage = nil
    }
}
