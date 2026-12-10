import EduFlow
import Foundation
import Testing

/// Tests for `GET /me` in the account card (offline, URL stub, no login).
///
/// `/me` returns exactly `{subdomain, username}` (API: `AuthService.current`
/// selects only those columns — no school-name field exists). Checked:
/// request shape and parsing, tolerance for unknown/missing fields, the
/// LocalCache fallback of `getCached`, failures without a cache, the
/// display resolution to login-saved TokenStore values, and rejection
/// of a previous user's path-keyed cached `/me` identity.
/// Serialized: the stub protocol handler is shared state within this suite.
@Suite(.serialized)
struct ProfileMeTests {

    private func client(cache: LocalCache? = nil) -> APIClient {
        APIClient(
            baseURL: { "http://127.0.0.1:8000/api/v1/" },
            token: { "abc" },
            session: ProfileMeStubProtocol.session(),
            cache: cache
        )
    }

    private func stub(status: Int, body: String) {
        ProfileMeStubProtocol.handler = { request in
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

    private func makeCache() -> (LocalCache, URL) {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("eduflow-me-\(UUID().uuidString)", isDirectory: true)
        return (LocalCache.isolated(directory), directory)
    }

    private func makeMe(username: String, subdomain: String) -> MeInfo {
        var me = MeInfo()
        me.username = username
        me.subdomain = subdomain
        return me
    }

    @Test("me ruft GET /me mit Bearer auf und parst subdomain und username")
    func meParsesSubdomainAndUsername() async throws {
        var seenPath: String?
        var seenMethod: String?
        var seenAuth: String?
        ProfileMeStubProtocol.handler = { request in
            seenPath = request.url?.path
            seenMethod = request.httpMethod
            seenAuth = request.value(forHTTPHeaderField: "Authorization")
            let data = #"{"subdomain":"schule","username":"lena"}"#.data(using: .utf8)!
            let response = HTTPURLResponse(
                url: request.url!, statusCode: 200, httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            return (data, response)
        }
        let me = try await AuthRepository(client: client()).me()
        #expect(seenPath?.hasSuffix("/me") == true)
        #expect(seenMethod == "GET")
        #expect(seenAuth == "Bearer abc")
        #expect(me.subdomain == "schule")
        #expect(me.username == "lena")

        // Same identity as saved at login: /me values are accepted.
        let display = AccountProfileDisplay.resolve(
            me: me, storedUsername: "lena", storedSubdomain: "schule"
        )
        #expect(display.username == "lena")
        #expect(display.school == "schule")
    }

    @Test("me toleriert unbekannte und fehlende Felder")
    func meToleratesUnknownAndMissingFields() async throws {
        // Extra fields (there is no school-name field in the API) are
        // ignored; a missing subdomain decodes as empty.
        stub(status: 200, body: #"{"username":"lena","school":"GibtsNicht","id":7}"#)
        let partial = try await AuthRepository(client: client()).me()
        #expect(partial.username == "lena")
        #expect(partial.subdomain.isEmpty)

        stub(status: 200, body: #"{}"#)
        let empty = try await AuthRepository(client: client()).me()
        #expect(empty.username.isEmpty)
        #expect(empty.subdomain.isEmpty)
    }

    @Test("me fällt bei Sitzungsfehler auf den LocalCache zurück")
    func meFallsBackToCacheWhenSessionFails() async throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("eduflow-me-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = LocalCache.isolated(directory)

        stub(status: 200, body: #"{"subdomain":"schule","username":"lena"}"#)
        _ = try await AuthRepository(client: client(cache: cache)).me()

        // Backend restart / invalid session: getCached serves the last
        // successful /me answer instead of throwing.
        stub(status: 401, body: #"{"error":"ungueltig","code":"TOKEN_INVALID"}"#)
        let cached = try await AuthRepository(client: client(cache: cache)).me()
        #expect(cached.username == "lena")
        #expect(cached.subdomain == "schule")

        // Same user: the cached identity matching the login still
        // displays after a finished load, and no hint is shown.
        let display = AccountProfileDisplay.resolve(
            me: cached, storedUsername: "lena", storedSubdomain: "schule",
            loadFinished: true
        )
        #expect(display.username == "lena")
        #expect(display.school == "schule")
        #expect(!display.showUnavailableHint)
    }

    @Test("Fremde gecachte Identität wird bei TOKEN_INVALID nie angezeigt")
    func crossUserCachedIdentityRejectedOnTokenInvalid() async throws {
        let (cache, directory) = makeCache()
        defer { try? FileManager.default.removeItem(at: directory) }

        // User A populates the shared path-keyed /me cache.
        stub(status: 200, body: #"{"subdomain":"schule-a","username":"anna"}"#)
        let seeded = try await AuthRepository(client: client(cache: cache)).me()
        #expect(seeded.username == "anna")
        #expect(seeded.subdomain == "schule-a")

        // User B (TokenStore identity bert/schule-b) opens settings;
        // /me fails and getCached serves A's entry at repository level.
        stub(status: 401, body: #"{"error":"ungueltig","code":"TOKEN_INVALID"}"#)
        let cached = try await AuthRepository(client: client(cache: cache)).me()
        #expect(cached.username == "anna") // flaw seeded: repo returns A

        // resolve rejects both mismatching fields: B shows, never A.
        let display = AccountProfileDisplay.resolve(
            me: cached, storedUsername: "bert", storedSubdomain: "schule-b",
            loadFinished: true
        )
        #expect(display.username == "bert")
        #expect(display.school == "schule-b")
        #expect(!display.showUnavailableHint)
    }

    @Test("Fremde gecachte Identität wird bei UPSTREAM nie angezeigt")
    func crossUserCachedIdentityRejectedOnUpstream() async throws {
        let (cache, directory) = makeCache()
        defer { try? FileManager.default.removeItem(at: directory) }

        stub(status: 200, body: #"{"subdomain":"schule-a","username":"anna"}"#)
        _ = try await AuthRepository(client: client(cache: cache)).me()

        // Same cross-user cache, now via the upstream fallback path.
        stub(status: 502, body: #"{"error":"kaputt","code":"UPSTREAM"}"#)
        let cached = try await AuthRepository(client: client(cache: cache)).me()
        #expect(cached.username == "anna")

        let display = AccountProfileDisplay.resolve(
            me: cached, storedUsername: "bert", storedSubdomain: "schule-b"
        )
        #expect(display.username == "bert")
        #expect(display.school == "schule-b")
    }

    @Test("Ablehnung abweichender /me-Felder wirkt je Feld, exakt ohne Case-Faltung")
    func displayRejectsMismatchedMeFieldsPerField() {
        // Subdomain-only mismatch: username matches, school falls back.
        let subOnly = AccountProfileDisplay.resolve(
            me: makeMe(username: "bert", subdomain: "schule-a"),
            storedUsername: "bert", storedSubdomain: "schule-b"
        )
        #expect(subOnly.username == "bert")
        #expect(subOnly.school == "schule-b")

        // Username-only mismatch: subdomain matches, username falls back.
        let userOnly = AccountProfileDisplay.resolve(
            me: makeMe(username: "anna", subdomain: "schule-b"),
            storedUsername: "bert", storedSubdomain: "schule-b"
        )
        #expect(userOnly.username == "bert")
        #expect(userOnly.school == "schule-b")

        // Exact comparison after trimming, no silent case-folding:
        // a casing difference is a mismatch, stored casing displays.
        let cased = AccountProfileDisplay.resolve(
            me: makeMe(username: "Bert", subdomain: "Schule-B"),
            storedUsername: "bert", storedSubdomain: "schule-b"
        )
        #expect(cased.username == "bert")
        #expect(cased.school == "schule-b")

        // Matching after trimming is accepted.
        let matching = AccountProfileDisplay.resolve(
            me: makeMe(username: " bert ", subdomain: " schule-b "),
            storedUsername: "bert", storedSubdomain: "schule-b"
        )
        #expect(matching.username == "bert")
        #expect(matching.school == "schule-b")
    }

    @Test("me ohne Cache reicht Fehler durch (UI fällt dann auf Login-Werte zurück)")
    func mePropagatesFailureWithoutCache() async throws {
        stub(status: 502, body: #"{"error":"kaputt","code":"UPSTREAM"}"#)
        do {
            _ = try await AuthRepository(client: client()).me()
            Issue.record("Fehler erwartet")
        } catch let error as APIError {
            #expect(error.code == "UPSTREAM")
            #expect(error.httpStatus == 502)
        }
    }

    @Test("Anzeige fällt ohne /me auf gespeicherte Login-Werte zurück")
    func displayFallsBackToStoredLoginValues() {
        // No /me result (call failed): TokenStore values saved at login.
        let stored = AccountProfileDisplay.resolve(
            me: nil, storedUsername: "  lena  ", storedSubdomain: " schule "
        )
        #expect(stored.username == "lena")
        #expect(stored.school == "schule")

        // Per-field fallback plus rejection: blank /me username falls
        // back, and a /me subdomain differing from the stored one is
        // rejected (a previous user's cache must never win).
        let mixed = AccountProfileDisplay.resolve(
            me: makeMe(username: "  ", subdomain: "neue-schule"),
            storedUsername: "lena",
            storedSubdomain: "schule"
        )
        #expect(mixed.username == "lena")
        #expect(mixed.school == "schule")

        // No stored identity to mismatch against: /me accepted as-is.
        let accepted = AccountProfileDisplay.resolve(
            me: makeMe(username: "lena", subdomain: "schule"),
            storedUsername: "", storedSubdomain: ""
        )
        #expect(accepted.username == "lena")
        #expect(accepted.school == "schule")
    }

    @Test("Anzeige ohne bekannte Werte bleibt leer, Initialen mit Platzhalter")
    func displayPlaceholdersWhenNothingKnown() {
        let empty = AccountProfileDisplay.resolve(
            me: makeMe(username: "", subdomain: ""),
            storedUsername: "",
            storedSubdomain: ""
        )
        #expect(empty.username.isEmpty)
        #expect(empty.school.isEmpty)
        #expect(empty.initials == "–")

        // Unavailable hint keys off resolved emptiness once a load has
        // finished — for a failed load (me nil) and for a successful
        // but empty /me (200 {} decoded to blanks) alike; not while
        // still loading, and not when login values resolved.
        #expect(AccountProfileDisplay.resolve(
            me: makeMe(username: "", subdomain: ""),
            storedUsername: "", storedSubdomain: "",
            loadFinished: true
        ).showUnavailableHint)
        #expect(AccountProfileDisplay.resolve(
            me: nil, storedUsername: "", storedSubdomain: "",
            loadFinished: true
        ).showUnavailableHint)
        #expect(!AccountProfileDisplay.resolve(
            me: nil, storedUsername: "", storedSubdomain: "",
            loadFinished: false
        ).showUnavailableHint)
        #expect(!AccountProfileDisplay.resolve(
            me: makeMe(username: "", subdomain: ""),
            storedUsername: "lena", storedSubdomain: "schule",
            loadFinished: true
        ).showUnavailableHint)

        #expect(AccountProfileDisplay(username: "lena mustermann", school: "").initials == "LM")
        #expect(AccountProfileDisplay(username: "lena", school: "").initials == "L")
    }
}

/// Stub protocol for this suite only, so parallel suites keep their own
/// handlers (same pattern as `CacheStubProtocol`).
final class ProfileMeStubProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (Data, HTTPURLResponse))?

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ProfileMeStubProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (data, response) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
