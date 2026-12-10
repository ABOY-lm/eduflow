import EduFlow
import Foundation
import Testing

/// Server-URL-Normalisierung (Issue #17, offline, ohne Netz).
///
/// Spiegelt die Android-Regeln aus `TokenStore.normalizeBaseUrl`
/// (Testfälle: `AuthPackageTest`, `baseUrl_normalize*`) und prüft die
/// mac-seitige Ablehnung offensichtlich ungültiger Eingaben, das
/// Speichern über `TokenStore.setBaseURL`, den Login-Server-Schritt
/// (`LoginViewModel.applyBaseURL`) und dass der Onboarding-Health-Check
/// gegen die normalisierte URL läuft. Serialisiert: der
/// MockURLProtocol-Handler ist geteilter Zustand.
@Suite(.serialized)
struct ServerURLNormalizationTests {

    private func makeStore() -> (store: TokenStore, defaults: UserDefaults, suite: String) {
        let suite = "de.eduflow.serverURLTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (TokenStore(defaults: defaults), defaults, suite)
    }

    // MARK: - normalizeBaseURL (Android rules)

    @Test("Nur IP tippen genügt: Scheme, Port und Pfad werden ergänzt")
    func normalizeAddsSchemePortAndPath() {
        #expect(TokenStore.normalizeBaseURL("192.168.1.5") == "http://192.168.1.5:3000/api/v1/")
        #expect(TokenStore.normalizeBaseURL("10.0.2.2") == "http://10.0.2.2:3000/api/v1/")
        // Port aus der Eingabe gewinnt (Demo-Server auf 3100).
        #expect(TokenStore.normalizeBaseURL("192.168.1.5:3100") == "http://192.168.1.5:3100/api/v1/")
        // Leerzeichen außen weg.
        #expect(TokenStore.normalizeBaseURL("  192.168.1.5  ") == "http://192.168.1.5:3000/api/v1/")
        // Hostname statt IP geht auch.
        #expect(TokenStore.normalizeBaseURL("mein-mac.local") == "http://mein-mac.local:3000/api/v1/")
        // Trailing-Slash-Varianten bleiben gleich.
        #expect(TokenStore.normalizeBaseURL("192.168.1.5/") == "http://192.168.1.5:3000/api/v1/")
        #expect(TokenStore.normalizeBaseURL("192.168.1.5///") == "http://192.168.1.5:3000/api/v1/")
    }

    @Test("HTTPS bekommt Port 443, HTTP den lokalen 3000")
    func normalizeUsesSchemeDefaultPort() {
        #expect(TokenStore.normalizeBaseURL("https://server/") == "https://server:443/api/v1/")
        #expect(TokenStore.normalizeBaseURL("https://192.168.1.5") == "https://192.168.1.5:443/api/v1/")
        // Ein gesetzter Port gewinnt auch bei https.
        #expect(TokenStore.normalizeBaseURL("https://192.168.1.5:8443") == "https://192.168.1.5:8443/api/v1/")
        // Der gemeldete Fall: vollständige HTTPS-Domain ohne Port darf
        // nicht auf den lokalen 3000 umgeschrieben werden.
        #expect(TokenStore.normalizeBaseURL("https://eduflow.eu1.netbird.services/")
            == "https://eduflow.eu1.netbird.services:443/api/v1/")
        #expect(TokenStore.normalizeBaseURL("https://eduflow.eu1.netbird.services")
            == "https://eduflow.eu1.netbird.services:443/api/v1/")
        #expect(TokenStore.normalizeBaseURL("https://eduflow.eu1.netbird.services/api/v1/")
            == "https://eduflow.eu1.netbird.services:443/api/v1/")
        // Groß-/Kleinschreibung des Schemes spielt keine Rolle.
        #expect(TokenStore.normalizeBaseURL("HTTPS://beispiel.de") == "https://beispiel.de:443/api/v1/")
        #expect(TokenStore.normalizeBaseURL("http://beispiel.de") == "http://beispiel.de:3000/api/v1/")
    }

    @Test("Vorhandener /api/v1-Pfad wird nie verdoppelt")
    func normalizeDoesNotDoubleApiPath() {
        #expect(TokenStore.normalizeBaseURL("10.0.2.2:3000/api/v1") == "http://10.0.2.2:3000/api/v1/")
        #expect(TokenStore.normalizeBaseURL("http://10.0.2.2:3000/api/v1") == "http://10.0.2.2:3000/api/v1/")
        #expect(TokenStore.normalizeBaseURL("http://10.0.2.2:3000/api/v1/") == "http://10.0.2.2:3000/api/v1/")
        #expect(TokenStore.normalizeBaseURL("http://10.0.2.2:3000/api/v1/api/v1")
            == "http://10.0.2.2:3000/api/v1/")
        // Bereits normalisierte URL bleibt unverändert (Idempotenz).
        #expect(TokenStore.normalizeBaseURL(TokenStore.defaultBaseURL) == TokenStore.defaultBaseURL)
        #expect(TokenStore.normalizeBaseURL("http://127.0.0.1:3000/api/v1/")
            == "http://127.0.0.1:3000/api/v1/")
    }

    @Test("Unterpfad nach /api/v1 bleibt erhalten")
    func normalizeKeepsSubPath() {
        #expect(TokenStore.normalizeBaseURL("http://host:3000/custom")
            == "http://host:3000/api/v1/custom/")
        #expect(TokenStore.normalizeBaseURL("http://host/custom/api/v1")
            == "http://host:3000/api/v1/custom/")
    }

    @Test("Unterpfad-URLs sind beim zweiten Normalisieren unverändert (Idempotenz)")
    func normalizeSubPathIsIdempotent() {
        // http: Erstdurchlauf aus reinem Unterpfad, danach Fixpunkt.
        let http = TokenStore.normalizeBaseURL("http://host:3000/custom")
        #expect(http == "http://host:3000/api/v1/custom/")
        #expect(TokenStore.normalizeBaseURL(http) == http)
        #expect(TokenStore.normalizeBaseURL(TokenStore.normalizeBaseURL(http)) == http)
        // Bereits normalisierte Unterpfad-URL (mit/ohne Trailing-Slash).
        #expect(TokenStore.normalizeBaseURL("http://host:3000/api/v1/custom")
            == "http://host:3000/api/v1/custom/")
        #expect(TokenStore.normalizeBaseURL("http://host:3000/api/v1/custom/")
            == "http://host:3000/api/v1/custom/")
        #expect(TokenStore.normalizeBaseURL("http://host:3000/api/v1/custom/deeper/")
            == "http://host:3000/api/v1/custom/deeper/")
        #expect(TokenStore.normalizeBaseURL(
            TokenStore.normalizeBaseURL("http://host:3000/api/v1/custom/deeper/"))
            == "http://host:3000/api/v1/custom/deeper/")
        // Wiederholter führender /api/v1-Pfad wird mehrfach entfernt.
        #expect(TokenStore.normalizeBaseURL("http://host:3000/api/v1/api/v1/custom")
            == "http://host:3000/api/v1/custom/")
        // https.
        let https = TokenStore.normalizeBaseURL("https://server/custom")
        #expect(https == "https://server:443/api/v1/custom/")
        #expect(TokenStore.normalizeBaseURL(https) == https)
        #expect(TokenStore.normalizeBaseURL("https://server:443/api/v1/custom/") == https)
        // IPv6.
        let ipv6 = TokenStore.normalizeBaseURL("http://[::1]:3000/custom")
        #expect(ipv6 == "http://[::1]:3000/api/v1/custom/")
        #expect(TokenStore.normalizeBaseURL(ipv6) == ipv6)
        #expect(TokenStore.normalizeBaseURL(TokenStore.normalizeBaseURL(ipv6)) == ipv6)
        let ipv6NoPort = TokenStore.normalizeBaseURL("http://[::1]/custom")
        #expect(ipv6NoPort == "http://[::1]:3000/api/v1/custom/")
        #expect(TokenStore.normalizeBaseURL(ipv6NoPort) == ipv6NoPort)
        // Exakter /api/v1-Pfad (Slash-Varianten) bleibt ohne Unterpfad.
        #expect(TokenStore.normalizeBaseURL("http://host:3000/api/v1")
            == "http://host:3000/api/v1/")
        #expect(TokenStore.normalizeBaseURL("http://host:3000/api/v1/")
            == "http://host:3000/api/v1/")
        #expect(TokenStore.normalizeBaseURL("http://host:3000/api/v1//")
            == "http://host:3000/api/v1/")
    }

    @Test("/api/v10-Segment wird nicht als API-Pfad entfernt")
    func normalizeDoesNotStripApiV10Segment() {
        // Segmentgrenze: "api/v10" ist kein "api/v1"-Segment.
        let once = TokenStore.normalizeBaseURL("http://host:3000/api/v10/custom")
        #expect(once == "http://host:3000/api/v1/api/v10/custom/")
        #expect(TokenStore.normalizeBaseURL(once) == once)
        #expect(TokenStore.normalizeBaseURL("http://host:3000/api/v1/api/v10/custom/")
            == once)
        // Auch ein nachgestelltes v10-Segment bleibt erhalten.
        let trailing = TokenStore.normalizeBaseURL("http://host/custom/api/v10")
        #expect(trailing == "http://host:3000/api/v1/custom/api/v10/")
        #expect(TokenStore.normalizeBaseURL(trailing) == trailing)
    }

    @Test("IPv6-Literale mit Klammern bekommen Port und Pfad")
    func normalizeSupportsIpv6Literals() {
        #expect(TokenStore.normalizeBaseURL("[::1]") == "http://[::1]:3000/api/v1/")
        #expect(TokenStore.normalizeBaseURL("[::1]:3100") == "http://[::1]:3100/api/v1/")
    }

    @Test("Kaputte Authority bleibt sichtbar unverändert (Android-Regel)")
    func normalizeKeepsBrokenAuthorityVisible() {
        // Zwei Ports sind keine gültige Authority: Eingabe wird (bis auf
        // das ergänzte Scheme) unverändert zurückgegeben, damit der
        // Fehler auffällt, statt still auf einen anderen Server zu zeigen.
        #expect(TokenStore.normalizeBaseURL("1.2.3.4:80:90") == "http://1.2.3.4:80:90")
    }

    @Test("Leer fällt auf den internen Default zurück")
    func normalizeBlankFallsBackToDefault() {
        #expect(TokenStore.normalizeBaseURL("") == TokenStore.defaultBaseURL)
        #expect(TokenStore.normalizeBaseURL("   ") == TokenStore.defaultBaseURL)
    }

    // MARK: - validatedBaseURL (mac rejection layer)

    @Test("Gültige Eingaben kommen normalisiert zurück")
    func validatedAcceptsNormalizableInput() {
        #expect(TokenStore.validatedBaseURL("192.168.1.5") == "http://192.168.1.5:3000/api/v1/")
        #expect(TokenStore.validatedBaseURL("https://server/") == "https://server:443/api/v1/")
        #expect(TokenStore.validatedBaseURL("http://10.0.2.2:3000/api/v1/")
            == "http://10.0.2.2:3000/api/v1/")
        #expect(TokenStore.validatedBaseURL("[::1]:3100") == "http://[::1]:3100/api/v1/")
        // Leer bleibt (wie bisher) der Default, kein Fehler.
        #expect(TokenStore.validatedBaseURL("") == TokenStore.defaultBaseURL)
        #expect(TokenStore.validatedBaseURL("   ") == TokenStore.defaultBaseURL)
    }

    @Test("validatedBaseURL ist idempotent für gespeicherte Unterpfad-URLs")
    func validatedIsIdempotentForStoredSubPathURL() {
        let stored = "http://host:3000/api/v1/custom/"
        #expect(TokenStore.validatedBaseURL(stored) == stored)
        #expect(TokenStore.validatedBaseURL(TokenStore.validatedBaseURL(stored) ?? "")
            == stored)
        let storedHTTPS = "https://server:443/api/v1/custom/"
        #expect(TokenStore.validatedBaseURL(storedHTTPS) == storedHTTPS)
        #expect(TokenStore.validatedBaseURL(TokenStore.validatedBaseURL(storedHTTPS) ?? "")
            == storedHTTPS)
        let storedIPv6 = "http://[::1]:3000/api/v1/custom/"
        #expect(TokenStore.validatedBaseURL(storedIPv6) == storedIPv6)
        #expect(TokenStore.validatedBaseURL(TokenStore.validatedBaseURL(storedIPv6) ?? "")
            == storedIPv6)
    }

    @Test("Offensichtlich Ungültiges wird abgelehnt")
    func validatedRejectsObviouslyInvalidInput() {
        // Kaputte Authority (doppelter Port, nicht-numerischer Port).
        #expect(TokenStore.validatedBaseURL("1.2.3.4:80:90") == nil)
        #expect(TokenStore.validatedBaseURL("192.168.1.5:abc") == nil)
        // Müll-Scheme bzw. fremdes Scheme: nur http/https sind Server.
        #expect(TokenStore.validatedBaseURL("ftp://server") == nil)
        #expect(TokenStore.validatedBaseURL("://192.168.1.5") == nil)
        // Fehlender Host.
        #expect(TokenStore.validatedBaseURL("http://") == nil)
        #expect(TokenStore.validatedBaseURL("http://:3000") == nil)
        // Leerzeichen in der Eingabe.
        #expect(TokenStore.validatedBaseURL("my host") == nil)
        #expect(TokenStore.validatedBaseURL("https://exa mple.de") == nil)
        // Port-Ränder: 0 und >65535 sind keine erreichbaren Ports.
        #expect(TokenStore.validatedBaseURL("192.168.1.5:0") == nil)
        #expect(TokenStore.validatedBaseURL("192.168.1.5:99999") == nil)
        #expect(TokenStore.validatedBaseURL("192.168.1.5:65535") == "http://192.168.1.5:65535/api/v1/")
    }

    // MARK: - setBaseURL

    @Test("setBaseURL speichert die normalisierte URL in den injizierten Defaults")
    func setBaseURLStoresNormalizedURL() {
        let made = makeStore()
        defer { made.defaults.removePersistentDomain(forName: made.suite) }
        #expect(made.store.setBaseURL("192.168.1.5"))
        #expect(made.store.baseURLString == "http://192.168.1.5:3000/api/v1/")
        #expect(made.defaults.string(forKey: "de.eduflow.baseURL") == "http://192.168.1.5:3000/api/v1/")
        // Frischer Store über denselben Defaults liest sie wieder ein.
        #expect(TokenStore(defaults: made.defaults).baseURLString == "http://192.168.1.5:3000/api/v1/")
        // Leere Eingabe bleibt der Default (bisheriges Verhalten).
        #expect(made.store.setBaseURL(""))
        #expect(made.store.baseURLString == TokenStore.defaultBaseURL)
    }

    @Test("setBaseURL lehnt Ungültiges ab und behält die alte URL")
    func setBaseURLRejectsInvalidAndKeepsPrevious() {
        let made = makeStore()
        defer { made.defaults.removePersistentDomain(forName: made.suite) }
        #expect(made.store.setBaseURL("192.168.1.5"))
        #expect(!made.store.setBaseURL("1.2.3.4:80:90"))
        #expect(made.store.baseURLString == "http://192.168.1.5:3000/api/v1/")
        #expect(made.defaults.string(forKey: "de.eduflow.baseURL") == "http://192.168.1.5:3000/api/v1/")
    }

    @Test("Im Demo-Modus erzwingt setBaseURL weiterhin den Demo-Server")
    func setBaseURLInDemoModeStaysDemo() {
        let made = makeStore()
        defer { made.defaults.removePersistentDomain(forName: made.suite) }
        made.store.startDemo()
        #expect(made.store.setBaseURL("1.2.3.4:80:90"))
        #expect(made.store.baseURLString == TokenStore.demoBaseURL)
        #expect(made.defaults.string(forKey: "de.eduflow.baseURL") == TokenStore.demoBaseURL)
    }

    // MARK: - LoginViewModel.applyBaseURL / login

    @Test("Login-Server-Schritt normalisiert gültige Eingabe ohne Fehler")
    @MainActor
    func loginApplyNormalizesValidInput() {
        let made = makeStore()
        defer { made.defaults.removePersistentDomain(forName: made.suite) }
        let vm = LoginViewModel(store: made.store)
        vm.baseURL = "192.168.1.5"
        vm.applyBaseURL()
        #expect(made.store.baseURLString == "http://192.168.1.5:3000/api/v1/")
        #expect(vm.baseURL == "http://192.168.1.5:3000/api/v1/")
        #expect(vm.error == nil)
    }

    @Test("Login-Server-Schritt meldet ungültige Eingabe statt sie zu speichern")
    @MainActor
    func loginApplyRejectsInvalidInput() {
        let made = makeStore()
        defer { made.defaults.removePersistentDomain(forName: made.suite) }
        let vm = LoginViewModel(store: made.store)
        vm.baseURL = "1.2.3.4:80:90"
        vm.applyBaseURL()
        #expect(vm.error?.code == ErrorCodes.validation)
        #expect(vm.error?.message == TokenStore.invalidServerURLMessage)
        // Gespeicherte URL bleibt der Default, Feld behält die Eingabe
        // zur Korrektur.
        #expect(made.store.baseURLString == TokenStore.defaultBaseURL)
        #expect(vm.baseURL == "1.2.3.4:80:90")
    }

    @Test("Login mit ungültiger Server-URL bleibt ohne Netzaufruf")
    @MainActor
    func loginWithInvalidServerSkipsNetwork() async throws {
        let made = makeStore()
        defer { made.defaults.removePersistentDomain(forName: made.suite) }
        MockURLProtocol.handler = { _ in
            Issue.record("Kein Netzaufruf erwartet")
            throw URLError(.unknown)
        }
        let vm = LoginViewModel(store: made.store)
        vm.username = "demo"
        vm.password = "demo"
        vm.baseURL = "ftp://server"
        #expect(await vm.login() == nil)
        #expect(vm.error?.code == ErrorCodes.validation)
        #expect(made.store.baseURLString == TokenStore.defaultBaseURL)
    }

    // MARK: - Onboarding health check

    @Test("Health-Check läuft gegen die normalisierte URL")
    @MainActor
    func healthCheckUsesNormalizedURL() async throws {
        let made = makeStore()
        defer { made.defaults.removePersistentDomain(forName: made.suite) }
        var capturedURL: URL?
        MockURLProtocol.handler = { request in
            capturedURL = request.url
            let body = #"{"status":"ok","version":"v9"}"#.data(using: .utf8)!
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (body, response)
        }
        let model = ServerCheckModel(store: made.store, session: MockURLProtocol.session())
        model.url = "192.168.1.5"
        await model.check()
        #expect(model.result == .ok(version: "v9"))
        #expect(capturedURL?.absoluteString == "http://192.168.1.5:3000/api/v1/health")

        model.url = "https://server/"
        await model.check()
        #expect(model.result == .ok(version: "v9"))
        #expect(capturedURL?.absoluteString == "https://server:443/api/v1/health")
    }

    @Test("Health-Check lehnt ungültige Eingabe ohne Netzaufruf ab")
    @MainActor
    func healthCheckRejectsInvalidInputWithoutNetwork() async throws {
        let made = makeStore()
        defer { made.defaults.removePersistentDomain(forName: made.suite) }
        MockURLProtocol.handler = { _ in
            Issue.record("Kein Netzaufruf erwartet")
            throw URLError(.unknown)
        }
        let model = ServerCheckModel(store: made.store, session: MockURLProtocol.session())
        model.url = "1.2.3.4:80:90"
        await model.check()
        #expect(model.result == .failed(message: TokenStore.invalidServerURLMessage))
    }
}
