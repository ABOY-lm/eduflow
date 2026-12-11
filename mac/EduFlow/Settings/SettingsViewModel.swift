import Foundation

/// Einstellungs-Logik (Paket A): frisch laden beim Öffnen, Fehler nie
/// als Sackgasse (Wiederholen, Server-Übernahme und Abmelden bleiben
/// immer erreichbar).
@MainActor
@Observable
public final class SettingsViewModel {
    public var values = SettingsValues()
    public var baseURL: String
    public var isLoading = false
    public var isSaving = false
    public var isClearing = false
    public var isLoggingOut = false
    public var error: APIError?
    public var clearMessage: String?
    /// Aktueller Stand des lokalen Offline-Caches (Anzeige bei
    /// „Cache leeren"); wird beim Öffnen und nach dem Leeren aktualisiert.
    public var localCacheCount = 0
    public var localCacheSizeInBytes = 0

    private let store: TokenStore
    private let localCache: LocalCache

    public init(store: TokenStore, localCache: LocalCache = .shared) {
        self.store = store
        self.localCache = localCache
        baseURL = store.baseURLString
        refreshLocalCacheInfo()
    }

    /// Stand des lokalen Caches neu einlesen (Anzeige aktualisieren).
    public func refreshLocalCacheInfo() {
        let stats = localCache.statistics
        localCacheCount = stats.count
        localCacheSizeInBytes = stats.sizeInBytes
    }

    /// Anzeigezeile zum lokalen Cache, etwa „Local cache: 3 entries, 12 KB".
    public var localCacheSummary: String {
        String(
            format: NSLocalizedString(
                "settings_local_cache_size",
                value: "Local cache: %lld entries, %@",
                comment: "Settings: local cache count and size"
            ),
            Int64(localCacheCount),
            ByteCountFormatter.string(
                fromByteCount: Int64(localCacheSizeInBytes), countStyle: .file
            )
        )
    }

    public func applyBaseURL() {
        store.setBaseURL(baseURL)
        baseURL = store.baseURLString
    }

    /// Beim Öffnen frisch laden (ohne Sitzung: nur Fehlertext).
    public func load(onSessionExpired: () -> Void) async {
        isLoading = true
        error = nil
        clearMessage = nil
        defer { isLoading = false }
        let repo = SettingsRepository(client: store.makeClient())
        do {
            let (_, loaded) = try await repo.load()
            values = loaded
        } catch let apiError as APIError {
            if SessionRecovery.forceLogout(error: apiError, isLoggedIn: store.isLoggedIn) {
                store.clear()
                onSessionExpired()
            } else {
                error = apiError
            }
        } catch {
            self.error = APIError(
                code: ErrorCodes.upstream,
                message: APIError.englishFallback(for: ErrorCodes.upstream)
            )
        }
        // Das Laden selbst kann einen Eintrag geschrieben haben.
        refreshLocalCacheInfo()
    }

    /// Speichern (Booleans als echte JSON-Bools).
    public func save(onSessionExpired: () -> Void) async {
        isSaving = true
        self.error = nil
        clearMessage = nil
        defer { isSaving = false }
        let repo = SettingsRepository(client: store.makeClient())
        do {
            values = try await repo.save(values)
        } catch let apiError as APIError {
            if SessionRecovery.forceLogout(error: apiError, isLoggedIn: store.isLoggedIn) {
                store.clear()
                onSessionExpired()
            } else {
                self.error = apiError
            }
        } catch {
            self.error = APIError(
                code: ErrorCodes.upstream,
                message: APIError.englishFallback(for: ErrorCodes.upstream)
            )
        }
    }

    /// Beide Caches leeren (Anzahlen melden, Einstellungen bleiben
    /// erhalten): zuerst den lokalen Offline-Cache — synchron und auch
    /// ohne Server erreichbar —, dann den Server-Cache. Scheitert der
    /// Server, bleibt die lokale Leerung bestehen und wird gemeldet.
    public func clearCache(onSessionExpired: () -> Void) async {
        isClearing = true
        self.error = nil
        clearMessage = nil
        defer { isClearing = false }
        let local = localCache.clearAll()
        refreshLocalCacheInfo()
        let repo = SettingsRepository(client: store.makeClient())
        do {
            let serverCount = try await repo.clearCache()
            // Während des Server-Aufrufs kann wieder etwas gelandet sein.
            refreshLocalCacheInfo()
            clearMessage = String(
                format: NSLocalizedString(
                    "settings_cache_cleared_both",
                    value: "Cache cleared (%d on the server, %d local entries removed).",
                    comment: "Einstellungen: Server- und lokalen Cache geleert"
                ),
                serverCount, local.removedCount
            )
        } catch let apiError as APIError {
            if SessionRecovery.forceLogout(error: apiError, isLoggedIn: store.isLoggedIn) {
                store.clear()
                onSessionExpired()
            } else {
                self.error = apiError
                clearMessage = Self.localClearedMessage(removedCount: local.removedCount)
                refreshLocalCacheInfo()
            }
        } catch {
            self.error = APIError(
                code: ErrorCodes.upstream,
                message: APIError.englishFallback(for: ErrorCodes.upstream)
            )
            clearMessage = Self.localClearedMessage(removedCount: local.removedCount)
            refreshLocalCacheInfo()
        }
    }

    /// Meldung für „lokal geleert, Server nicht erreicht".
    private static func localClearedMessage(removedCount: Int) -> String {
        String(
            format: NSLocalizedString(
                "settings_local_cache_cleared",
                value: "Local cache cleared (%lld entries removed); the server cache could not be cleared.",
                comment: "Settings: only local cache cleared"
            ),
            Int64(removedCount)
        )
    }

    /// Abmelden (serverseitig best-effort, lokal immer).
    public func logout() async {
        isLoggingOut = true
        defer { isLoggingOut = false }
        let repo = AuthRepository(client: store.makeClient())
        try? await repo.logout()
        store.clear()
    }
}

/// Geräte-Logik (Paket A): eigene Sitzungen listen und widerrufen.
@MainActor
@Observable
public final class DevicesViewModel {
    public var devices: [DeviceInfo] = []
    public var isLoading = false
    public var error: APIError?

    private let store: TokenStore

    public init(store: TokenStore) {
        self.store = store
    }

    public func load(onSessionExpired: () -> Void) async {
        isLoading = true
        self.error = nil
        defer { isLoading = false }
        let repo = SettingsRepository(client: store.makeClient())
        do {
            devices = try await repo.devices()
        } catch let apiError as APIError {
            if SessionRecovery.forceLogout(error: apiError, isLoggedIn: store.isLoggedIn) {
                store.clear()
                onSessionExpired()
            } else {
                self.error = apiError
            }
        } catch {
            self.error = APIError(
                code: ErrorCodes.upstream,
                message: APIError.englishFallback(for: ErrorCodes.upstream)
            )
        }
    }

    public func revoke(_ device: DeviceInfo, onSessionExpired: () -> Void) async {
        self.error = nil
        let repo = SettingsRepository(client: store.makeClient())
        do {
            try await repo.revokeDevice(id: device.id)
            devices.removeAll { $0.id == device.id }
        } catch let apiError as APIError {
            if SessionRecovery.forceLogout(error: apiError, isLoggedIn: store.isLoggedIn) {
                store.clear()
                onSessionExpired()
            } else {
                self.error = apiError
            }
        } catch {
            self.error = APIError(
                code: ErrorCodes.upstream,
                message: APIError.englishFallback(for: ErrorCodes.upstream)
            )
        }
    }
}
