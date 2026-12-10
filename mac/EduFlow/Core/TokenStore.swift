import Foundation

/// Einzige Sitzungsablage (Paket 0, eingefroren).
///
/// Der Token liegt in einer Datei mit Nur-Besitzer-Rechten (0600) im
/// Application-Support-Verzeichnis — bewusst keine Keychain: Bei
/// Ad-hoc-Signierung ändert jeder Build die Signatur, sodass macOS bei
/// jedem Start einen Schlüsselbund-Dialog („EduFlow möchte auf Ihre
/// vertraulichen Informationen zugreifen") zeigen würde. Die Datei löst
/// keinerlei System-Dialog aus. Basis-URL plus Anzeige-Felder liegen
/// weiter in den UserDefaults. Der Token erscheint nie in UI oder Logs.
///
/// Teilbar über Isolation hinweg: Schreiben passiert auf dem Haupt-Thread
/// (SwiftUI-Konvention für beobachtbare Modelle), Lesen kopiert nur kurze
/// Zeichenketten für den Netzwerk-Client.
@Observable
public final class TokenStore: @unchecked Sendable {
    /// Default aus der Plan-Datei (lokaler Server, kein Emulator-Loopback).
    public static let defaultBaseURL = "http://127.0.0.1:3000/api/v1/"
    public static let demoBaseURL = "http://127.0.0.1:3100/api/v1/"

    private static let defaultsBaseURL = "de.eduflow.baseURL"
    private static let defaultsSubdomain = "de.eduflow.subdomain"
    private static let defaultsUsername = "de.eduflow.username"
    private static let defaultsExpires = "de.eduflow.expires"
    private static let defaultsDemoMode = "de.eduflow.demoMode"
    // Local notification preferences (issue #10), each defaulting to on.
    // Deliberately distinct from the baseline keys in
    // `NotificationBaselineStore` (`de.eduflow.notifications.messages`
    // etc.), which remember seen item IDs rather than toggles.
    private static let defaultsNotificationMessages = "de.eduflow.notifications.prefs.messages"
    private static let defaultsNotificationHomework = "de.eduflow.notifications.prefs.homework"
    private static let defaultsNotificationGrades = "de.eduflow.notifications.prefs.grades"
    // Locally seen message IDs (issue #22). Must match `seenKey` in
    // `MessagesViewModel`, where the seen state lives; logout removes
    // it here so a different account never inherits it.
    private static let defaultsSeenMessages = "de.eduflow.seenMessages"
    private static let tokenFileName = "session.token"

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let localCache: LocalCache

    public private(set) var token: String = ""
    public private(set) var baseURLString: String = TokenStore.defaultBaseURL
    public private(set) var subdomain: String = ""
    public private(set) var username: String = ""
    public private(set) var expires: String = ""
    public private(set) var isDemo = false

    /// Notification toggles (issue #10), stored locally in UserDefaults
    /// under `de.eduflow.notifications.prefs.*`; every category defaults
    /// to enabled, matching `NotificationCategories.all`.
    public private(set) var notificationMessagesEnabled = true
    public private(set) var notificationHomeworkEnabled = true
    public private(set) var notificationGradesEnabled = true

    public var isLoggedIn: Bool { !token.isEmpty }

    /// Categories the notification engine may report, from the toggles.
    public var notificationCategories: NotificationCategories {
        var categories: NotificationCategories = []
        if notificationMessagesEnabled { categories.insert(.messages) }
        if notificationHomeworkEnabled { categories.insert(.homework) }
        if notificationGradesEnabled { categories.insert(.grades) }
        return categories
    }

    /// Whether any notification category is enabled at all.
    public var notificationsEnabled: Bool { notificationCategories != .none }

    public init(defaults: UserDefaults = .standard, cache: LocalCache = .shared) {
        self.defaults = defaults
        self.localCache = cache
        let stored = Self.readToken()
        token = stored
        let base = defaults.string(forKey: Self.defaultsBaseURL) ?? ""
        baseURLString = base.isEmpty ? Self.defaultBaseURL : base
        subdomain = defaults.string(forKey: Self.defaultsSubdomain) ?? ""
        username = defaults.string(forKey: Self.defaultsUsername) ?? ""
        expires = defaults.string(forKey: Self.defaultsExpires) ?? ""
        isDemo = defaults.bool(forKey: Self.defaultsDemoMode)
        notificationMessagesEnabled = Self.storedNotificationToggle(
            defaults, key: Self.defaultsNotificationMessages)
        notificationHomeworkEnabled = Self.storedNotificationToggle(
            defaults, key: Self.defaultsNotificationHomework)
        notificationGradesEnabled = Self.storedNotificationToggle(
            defaults, key: Self.defaultsNotificationGrades)
        if token.isEmpty {
            subdomain = ""
            username = ""
            expires = ""
        }
    }

    private static func storedNotificationToggle(_ defaults: UserDefaults, key: String) -> Bool {
        // Absent key means "never touched" -> default on.
        defaults.object(forKey: key) as? Bool ?? true
    }

    public func setNotificationMessagesEnabled(_ enabled: Bool) {
        notificationMessagesEnabled = enabled
        defaults.set(enabled, forKey: Self.defaultsNotificationMessages)
    }

    public func setNotificationHomeworkEnabled(_ enabled: Bool) {
        notificationHomeworkEnabled = enabled
        defaults.set(enabled, forKey: Self.defaultsNotificationHomework)
    }

    public func setNotificationGradesEnabled(_ enabled: Bool) {
        notificationGradesEnabled = enabled
        defaults.set(enabled, forKey: Self.defaultsNotificationGrades)
    }

    public func save(token: String, expires: String, subdomain: String, username: String) {
        Self.writeToken(token)
        self.token = token
        self.expires = expires
        self.subdomain = subdomain
        self.username = username
        defaults.set(expires, forKey: Self.defaultsExpires)
        defaults.set(subdomain, forKey: Self.defaultsSubdomain)
        defaults.set(username, forKey: Self.defaultsUsername)
    }

    /// Lokalen Speicher immer leeren (gilt auch bei Netz- oder Token-Fehler).
    public func clear() {
        let wasDemo = isDemo
        Self.deleteToken()
        token = ""
        subdomain = ""
        username = ""
        expires = ""
        isDemo = false
        defaults.removeObject(forKey: Self.defaultsSubdomain)
        defaults.removeObject(forKey: Self.defaultsUsername)
        defaults.removeObject(forKey: Self.defaultsExpires)
        defaults.removeObject(forKey: Self.defaultsDemoMode)
        // Issue #22: per-account seen state must not survive logout, or
        // the next account inherits the previous one's read markers and
        // notification baselines (the next account would then miss
        // notifications for items already in the old baseline).
        defaults.removeObject(forKey: Self.defaultsSeenMessages)
        NotificationBaselineStore(defaults: defaults).reset()
        // Issue #16 coordination: the path-keyed `LocalCache` (including
        // `/me`) would otherwise serve the previous user's payloads to
        // the next session whenever the backend is unreachable.
        localCache.clear()
        // Deliberately NOT removed: the notification toggle prefs
        // (`de.eduflow.notifications.prefs.*`, issue #10) survive logout.
        if wasDemo {
            baseURLString = Self.defaultBaseURL
            defaults.removeObject(forKey: Self.defaultsBaseURL)
        }
    }

    /// Erzwingt für Demo-Sitzungen den lokalen Fake-Server.
    public func startDemo() {
        isDemo = true
        baseURLString = Self.demoBaseURL
        defaults.set(true, forKey: Self.defaultsDemoMode)
        defaults.set(Self.demoBaseURL, forKey: Self.defaultsBaseURL)
    }

    public func stopDemo() {
        isDemo = false
        baseURLString = Self.defaultBaseURL
        defaults.removeObject(forKey: Self.defaultsDemoMode)
        defaults.removeObject(forKey: Self.defaultsBaseURL)
    }

    /// Stores the server URL, normalized like Android (issue #17).
    /// Obviously invalid input is rejected (returns `false`) and the
    /// previously stored URL stays untouched, so callers can show
    /// `invalidServerURLMessage` instead of building requests against a
    /// broken URL. Empty input falls back to `defaultBaseURL` as before;
    /// in demo mode the demo server always wins (unchanged behaviour).
    @discardableResult
    public func setBaseURL(_ url: String) -> Bool {
        if isDemo {
            baseURLString = Self.demoBaseURL
            defaults.set(Self.demoBaseURL, forKey: Self.defaultsBaseURL)
            return true
        }
        guard let value = Self.validatedBaseURL(url) else { return false }
        baseURLString = value
        defaults.set(value, forKey: Self.defaultsBaseURL)
        return true
    }

    // MARK: - Server URL normalization (issue #17, ported from Android)

    /// Path the app appends — all API routes live under `/api/v1`.
    /// Mirrors `API_PATH` in Android `TokenStore.kt`.
    private static let apiPath = "/api/v1"

    /// Authority as `host` or `host:port`; host may be a bracketed IPv6
    /// literal. Mirrors the `AUTHORITY` regex in Android `TokenStore.kt`.
    private static let authorityRegex: NSRegularExpression? = try? NSRegularExpression(
        pattern: #"^(\[[^\]]+\]|[^:/?#]+)(:\d+)?$"#)

    /// Default port per scheme, mirroring Android `defaultPortFor`: only
    /// `https` gets 443 (behind a TLS reverse proxy the app runs there,
    /// 3000 would be closed); everything else gets the local port 3000.
    private static func defaultPortString(for scheme: String) -> String {
        scheme == "https" ? ":443" : ":3000"
    }

    /// Splits `host` / `host:port` (host may be `[::1]`), or `nil` when the
    /// authority is neither. The port group keeps its leading `:` and is
    /// empty when absent, exactly like Android's regex groups.
    private static func parseAuthority(_ authority: String) -> (host: String, port: String)? {
        guard let regex = authorityRegex else { return nil }
        let fullRange = NSRange(location: 0, length: authority.utf16.count)
        guard let match = regex.firstMatch(in: authority, range: fullRange),
              match.range.location == 0,
              match.range.length == fullRange.length,
              match.numberOfRanges > 1,
              let hostRange = Range(match.range(at: 1), in: authority)
        else { return nil }
        var port = ""
        if match.numberOfRanges > 2 {
            let portRange = match.range(at: 2)
            if portRange.location != NSNotFound,
               let validRange = Range(portRange, in: authority) {
                port = String(authority[validRange])
            }
        }
        return (String(authority[hostRange]), port)
    }

    private static func removeSuffixOnce(_ value: String, _ suffix: String) -> String {
        guard value.hasSuffix(suffix) else { return value }
        return String(value.dropLast(suffix.count))
    }

    /// Normalizes a typed server address, mirroring Android
    /// `normalizeBaseUrl` (TokenStore.kt) almost rule for rule: adds the
    /// scheme (`http` when missing, lowercased otherwise), adds the
    /// scheme's default port when none is given (http → 3000, https → 443),
    /// strips any existing `/api/v1` suffixes (repeatedly, so the path
    /// never doubles) and appends `/api/v1/` plus any remaining sub-path.
    ///
    /// macOS additionally strips a *leading* `/api/v1` segment (repeatedly
    /// and segment-boundary aware, so `/api/v10/...` is kept as sub-path):
    /// a stored URL is re-applied on login, and without the leading strip
    /// re-normalizing `.../api/v1/custom/` would grow it by one `/api/v1`
    /// per pass. Android's `normalizeBaseUrl` only strips trailing
    /// `/api/v1`, so Android has the same growth for a leading `/api/v1`
    /// plus sub-path; this intentionally deviates from Android to make
    /// normalization idempotent for all inputs.
    ///
    ///     192.168.1.5      -> http://192.168.1.5:3000/api/v1/
    ///     https://server/  -> https://server:443/api/v1/
    ///
    /// Blank input falls back to `defaultBaseURL` (never an empty URL).
    /// A broken authority (e.g. two ports, `1.2.3.4:80:90`) is returned
    /// with only the scheme added, unchanged — like Android, so the
    /// mistake stays visible. Use `validatedBaseURL` to reject those.
    public static func normalizeBaseURL(_ raw: String) -> String {
        var input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while input.hasSuffix("/") { input.removeLast() }
        if input.isEmpty { return defaultBaseURL }

        // Add scheme when missing.
        let withScheme = input.contains("://") ? input : "http://\(input)"

        // Scheme is case-insensitive; stored lowercase so comparisons
        // (and the port default below) do not depend on the typing.
        guard let schemeEnd = withScheme.range(of: "://") else { return withScheme }
        let scheme = String(withScheme[..<schemeEnd.lowerBound]).lowercased()
        let rest = String(withScheme[schemeEnd.upperBound...])

        // Split authority from path so the authority can be checked alone.
        let slashIndex = rest.firstIndex(of: "/")
        let authority = slashIndex.map { String(rest[..<$0]) } ?? rest
        let path = slashIndex.map { String(rest[rest.index(after: $0)...]) } ?? ""

        // Authority must be host or host:port, otherwise change nothing:
        // a broken input must surface as an error, not silently point at
        // a different server.
        guard let parsed = parseAuthority(authority) else { return withScheme }
        let port = parsed.port.isEmpty ? defaultPortString(for: scheme) : parsed.port

        // Avoid a doubled API path. Removing only the last occurrence
        // would leave "api/v1" behind on ".../api/v1/api/v1", hence the
        // loop; the bare path without leading slash must go too.
        var cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let bareApiPath = "api/v1"
        // Leading strip (see doc comment: idempotence on re-apply).
        // Segment-boundary aware: only an exact "api/v1" segment goes,
        // so "api/v10/..." is kept as sub-path.
        while cleanPath == bareApiPath || cleanPath.hasPrefix(bareApiPath + "/") {
            cleanPath = String(cleanPath.dropFirst(bareApiPath.count))
            cleanPath = cleanPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        while cleanPath.hasSuffix(apiPath) || cleanPath == bareApiPath {
            cleanPath = removeSuffixOnce(cleanPath, apiPath)
            cleanPath = removeSuffixOnce(cleanPath, bareApiPath)
            cleanPath = cleanPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }

        var result = "\(scheme)://\(parsed.host)\(port)\(apiPath)/"
        if !cleanPath.isEmpty { result += "\(cleanPath)/" }
        return result
    }

    /// `normalizeBaseURL` plus rejection of obviously invalid input:
    /// internal whitespace, a scheme other than http/https, a broken
    /// authority, or a port outside 1...65535 all yield `nil`. Blank
    /// input still falls back to `defaultBaseURL`.
    public static func validatedBaseURL(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return defaultBaseURL }
        if trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) != nil { return nil }

        let normalized = normalizeBaseURL(trimmed)
        guard let schemeEnd = normalized.range(of: "://") else { return nil }
        let scheme = String(normalized[..<schemeEnd.lowerBound])
        guard scheme == "http" || scheme == "https" else { return nil }

        let rest = normalized[schemeEnd.upperBound...]
        let authority = String(rest.prefix(while: { $0 != "/" }))
        guard let parsed = parseAuthority(authority), !parsed.port.isEmpty,
              let portNumber = Int(parsed.port.dropFirst()),
              (1...65535).contains(portNumber)
        else { return nil }
        return normalized
    }

    /// Message shown when a typed server address is obviously invalid
    /// (issue #17): the stored URL is kept, the user corrects the input.
    public static var invalidServerURLMessage: String {
        NSLocalizedString(
            "server_url_invalid",
            value: "Invalid server address. Enter an IP address or host name, optionally with port (e.g. 192.168.1.5).",
            comment: "Server URL: invalid server address")
    }

    /// API-Client mit lebendigen Werten (Token und URL werden pro
    /// Request gelesen, kein Neuaufbau nach Login nötig).
    public func makeClient(session: URLSession? = nil) -> APIClient {
        APIClient(
            baseURL: { [weak self] in self?.baseURLString ?? TokenStore.defaultBaseURL },
            token: { [weak self] in self?.token },
            session: session ?? TokenStore.defaultSession(),
            // Nur die App verdraengt den lokalen Rückfall: Faellt das
            // Backend nach einem Neustart aus, zeigt die App weiter die
            // zuletzt geladenen Daten statt den Login zu erzwingen.
            cache: localCache
        )
    }

    public static func defaultSession() -> URLSession {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        return URLSession(configuration: config)
    }

    // MARK: - Token-Datei ( privat, nie Token loggen )

    /// Ablageort im Sandbox-Container (ohne Zusatz-Entitlement les- und
    /// schreibbar, löst keinen System-Dialog aus).
    private static func tokenFileURL() -> URL? {
        guard let base = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first else {
            return nil
        }
        let directory = base.appendingPathComponent("de.eduflow.EduFlow", isDirectory: true)
        do {
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            return nil
        }
        return directory.appendingPathComponent(tokenFileName, isDirectory: false)
    }

    private static func readToken() -> String {
        guard let url = tokenFileURL(),
            let data = try? Data(contentsOf: url),
            let token = String(data: data, encoding: .utf8),
            !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return ""
        }
        return token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func writeToken(_ token: String) {
        guard let url = tokenFileURL(),
            let data = token.data(using: .utf8)
        else {
            return
        }
        do {
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: url.path
            )
        } catch {
            return
        }
    }

    private static func deleteToken() {
        guard let url = tokenFileURL() else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
