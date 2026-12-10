import Foundation

/// 401-Entscheidung ohne Netz und ohne Speicher-Zugriff (testbar):
/// Mit gespeicherter Sitzung leeren und zum Login, ohne Sitzung nur
/// Fehlertext (kein Eager-Load-Spam beim Start). Mit totem Token nie
/// Server-Abmelden (das erzeugte nur zusätzliches Rauschen).
public enum SessionRecovery {
    public static func forceLogout(error: APIError, isLoggedIn: Bool) -> Bool {
        error.needsReLogin && isLoggedIn
    }
}

/// Ergebnis einer Anmelde-Aktion für die Navigation (wird genau einmal
/// verbraucht — sonst baut die Zurück-Navigation eine Schleife).
public enum LoginAction: Equatable, Sendable {
    case twoFA(pending: String)
    case loggedIn(route: Route)
}

/// Anmelde-Logik (dumm bleibt die Ansicht, Netzwerk bleibt im Repository).
@MainActor
@Observable
public final class LoginViewModel {
    public var username = ""
    public var password = ""
    public var device = Host.current().localizedName ?? ""
    public var baseURL: String
    public var isLoading = false
    public var error: APIError?

    private let store: TokenStore

    public init(store: TokenStore) {
        self.store = store
        baseURL = store.baseURLString
    }

    public func applyBaseURL() {
        if store.setBaseURL(baseURL) {
            baseURL = store.baseURLString
            clearError()
        } else {
            // Obviously invalid input (#17): keep the typed text for
            // correction, show the message, stored URL stays untouched.
            error = APIError(
                code: ErrorCodes.validation,
                message: TokenStore.invalidServerURLMessage
            )
        }
    }

    public func startDemo() async -> LoginAction? {
        store.startDemo()
        username = "demo"
        password = "demo"
        return await login()
    }

    public func stopDemo() {
        store.stopDemo()
        clearError()
    }

    /// Fehler zurücksetzen (wird beim Tippen aufgerufen).
    public func clearError() {
        error = nil
    }

    /// Anmelden: ok → Sitzung speichern plus Startseite laden;
    /// Zwei-Faktor-Pflicht → Zwischen-Token für genau eine Navigation.
    public func login() async -> LoginAction? {
        // Normalize the typed server address first (#17): an invalid one
        // is rejected with `applyBaseURL`'s message instead of sending
        // the login against a broken URL.
        applyBaseURL()
        guard error == nil else { return nil }
        isLoading = true
        error = nil
        defer { isLoading = false }
        let repo = AuthRepository(client: store.makeClient())
        do {
            let result = try await repo.login(
                username: username,
                password: password,
                subdomain: "",
                device: device
            )
            switch result {
            case .twoFaRequired(let pending, _):
                return .twoFA(pending: pending)
            case .loggedIn(let token, let expires, let sub, let user):
                store.save(token: token, expires: expires, subdomain: sub, username: user)
                return .loggedIn(route: await landing())
            }
        } catch let apiError as APIError {
            error = apiError
            return nil
        } catch {
            self.error = APIError(
                code: ErrorCodes.upstream,
                message: APIError.englishFallback(for: ErrorCodes.upstream)
            )
            return nil
        }
    }

    /// Eingestellte Startseite laden (best-effort, sonst Übersicht).
    private func landing() async -> Route {
        let repo = SettingsRepository(client: store.makeClient())
        if let (_, values) = try? await repo.load() {
            return values.landingRoute()
        }
        return .overview
    }
}

/// Zwei-Faktor-Logik (Code aus E-Mail oder App).
@MainActor
@Observable
public final class TwoFAViewModel {
    public var code = ""
    public var isLoading = false
    public var error: APIError?
    /// Ablaufuhr des Zwischen-Tokens (zehn Minuten ab Code-Schritt).
    public let expiry: PendingTokenExpiry
    /// Lokal abgelaufen: Eingabe gesperrt, Meldung sichtbar, zurück zum Login.
    public private(set) var expired = false

    private let store: TokenStore

    public init(store: TokenStore, issuedAt: Date = Date()) {
        self.store = store
        self.expiry = PendingTokenExpiry(issuedAt: issuedAt)
    }

    /// Fehler zurücksetzen (wird beim Tippen aufgerufen).
    public func clearError() {
        error = nil
    }

    /// Ziffernfilter und Längenbegrenzung (wird beim Tippen aufgerufen).
    public func sanitizeCode() {
        let filtered = TwoFactorCode.filter(code)
        if filtered != code {
            code = filtered
        }
    }

    /// Vollständiger Code und keine laufende Anfrage.
    public var canSubmit: Bool {
        !expired && !isLoading && TwoFactorCode.isComplete(code)
    }

    /// Ablauf lokal übernehmen: klare Meldung im bestehenden Fehlerformat
    /// (`PENDING_INVALID`), damit die Ansicht sie wie eine Server-Meldung zeigt.
    public func markExpired() {
        guard !expired else { return }
        expired = true
        error = APIError(
            code: ErrorCodes.pendingInvalid,
            message: APIError.englishFallback(for: ErrorCodes.pendingInvalid)
        )
    }

    /// Abschluss: ok → Sitzung speichern plus Startseite laden.
    public func submit(pendingToken: String) async -> Route? {
        guard !expired else {
            markExpired()
            return nil
        }
        guard TwoFactorCode.isComplete(code) else {
            self.error = APIError(
                code: ErrorCodes.validation,
                message: APIError.englishFallback(for: ErrorCodes.validation)
            )
            return nil
        }
        isLoading = true
        self.error = nil
        defer { isLoading = false }
        let repo = AuthRepository(client: store.makeClient())
        do {
            let result = try await repo.submit2FA(pendingToken: pendingToken, code: code)
            switch result {
            case .loggedIn(let token, let expires, let sub, let user):
                store.save(token: token, expires: expires, subdomain: sub, username: user)
                let settings = SettingsRepository(client: store.makeClient())
                if let (_, values) = try? await settings.load() {
                    return values.landingRoute()
                }
                return .overview
            case .twoFaRequired:
                self.error = APIError(
                    code: ErrorCodes.upstream,
                    message: APIError.englishFallback(for: ErrorCodes.upstream)
                )
                return nil
            }
        } catch let apiError as APIError {
            if apiError.code == ErrorCodes.pendingInvalid {
                // Server sagt dasselbe wie die lokale Uhr: Zwischenschritt weg.
                expired = true
            }
            if SessionRecovery.forceLogout(error: apiError, isLoggedIn: store.isLoggedIn) {
                store.clear()
            }
            self.error = apiError
            return nil
        } catch {
            self.error = APIError(
                code: ErrorCodes.upstream,
                message: APIError.englishFallback(for: ErrorCodes.upstream)
            )
            return nil
        }
    }
}
