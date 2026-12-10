import EduFlow
import Foundation
import Testing

/// Tests for `GET /me` in the account card (offline, URL stub, no login).
///
/// `/me` returns exactly `{subdomain, username}` (API: `AuthService.current`
/// selects only those columns — no school-name field exists). Checked:
/// request shape and parsing, tolerance for unknown/missing fields, the
/// LocalCache fallback of `getCached`, failures without a cache, and the
/// display resolution that falls back to the login-saved TokenStore values.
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

        // Fresh /me values win over the login-saved TokenStore values.
        let display = AccountProfileDisplay.resolve(
            me: me, storedUsername: "alt", storedSubdomain: "alte-schule"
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

        // Per-field fallback: blank /me username falls back, a fresh
        // subdomain still wins.
        let mixed = AccountProfileDisplay.resolve(
            me: makeMe(username: "  ", subdomain: "neue-schule"),
            storedUsername: "lena",
            storedSubdomain: "schule"
        )
        #expect(mixed.username == "lena")
        #expect(mixed.school == "neue-schule")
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
