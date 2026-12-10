import Foundation
import ObjectiveC

/// Meldung bei Sprachwechsel: Die Auswahl wird sofort im laufenden Prozess
/// aktiv (kein Neustart). Ansichten hören darauf und rendern neu.
public extension Notification.Name {
    static let appLanguageDidChange = Notification.Name("de.eduflow.appLanguageDidChange")
}

/// Laufzeit-Überlagerung für die App-Sprache (ohne Neustart).
///
/// Die Persistenz im System-Schlüssel `AppleLanguages` wirkt erst beim
/// nächsten Start; diese Überlagerung schließt die Lücke im laufenden
/// Prozess, indem `NSLocalizedString` (via `Bundle.main`) sofort die
/// gewählte Sprache liefert. SwiftUI-Texte (`LocalizedStringKey`) folgen
/// zusätzlich der `locale`-Umgebung (siehe `OnboardingFlow`).
/// Die Datei-Suche ist injizierbar (`bundle:`), damit Tests mit
/// synthetischen Bundles offline laufen.
public enum BundleLanguageOverride {
    /// Liest `key` aus `<code>.lproj/Localizable.strings` in `bundle`.
    /// Gibt nil zurück, wenn nichts gefunden ist (Aufrufer fällt auf Super zurück).
    public static func lookup(key: String, table: String?, in bundle: Bundle, code: String) -> String? {
        guard table == nil || table == "Localizable" else { return nil }
        guard let dict = AppLocalizations.table(for: code, in: bundle) else { return nil }
        return dict[key]
    }

    /// Überlagerung aktivieren (Default: `Bundle.main`). Harmlos, wenn `code`
    /// nil ist oder kein `lproj` existiert (reiner Super-Fallback).
    public static func activate(code: String?, in bundle: Bundle = .main) {
        if !(bundle is AppLanguageBundle) {
            object_setClass(bundle, AppLanguageBundle.self)
        }
        liveLanguageLock.lock()
        liveLanguageCode = code
        liveLanguageTables = [:]
        liveLanguageLock.unlock()
    }
}

/// Bundle-Unterklasse für die Live-Sprache (nur via `BundleLanguageOverride`
/// auf `Bundle.main` gelegt).
///
/// Bewusst OHNE eigene Stored Properties (sonst wäre der Isa-Tausch auf der
/// bestehenden `Bundle.main`-Instanz speicherunsicher): Der Zustand liegt in
/// datei-privaten Statiken unten; die Klasse ändert nur die Methoden-Dispatch.
final class AppLanguageBundle: Bundle {
    override func localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        let table = tableName ?? "Localizable"
        liveLanguageLock.lock()
        guard let code = liveLanguageCode, table == "Localizable" else {
            liveLanguageLock.unlock()
            return super.localizedString(forKey: key, value: value, table: tableName)
        }
        if let hit = liveLanguageTables[code]?[key] {
            liveLanguageLock.unlock()
            return hit
        }
        liveLanguageLock.unlock()
        // Datei lesen AUSSERHALB der Sperre (IO + Super nie unter Lock).
        let dict = AppLocalizations.table(for: code, in: Bundle.main) ?? [:]
        liveLanguageLock.lock()
        if liveLanguageCode == code {
            liveLanguageTables[code] = dict
        }
        let hit = liveLanguageTables[code]?[key]
        liveLanguageLock.unlock()
        if let hit {
            return hit
        }
        return super.localizedString(forKey: key, value: value, table: tableName)
    }
}

/// Zustand der Live-Überlagerung (Datei-privat; nur via `BundleLanguageOverride`).
private let liveLanguageLock = NSLock()
private var liveLanguageCode: String?
/// Gelesene Tabellen je Code (`[:]` = Datei fehlt, reiner Super-Fallback).
private var liveLanguageTables: [String: [String: String]] = [:]

/// Onboarding state (pure logic, no UI/network, testable).
///
/// Shown only while logged out and the completed onboarding version is
/// behind `currentOnboardingVersion`. Installs that finished the legacy
/// V1 flow (boolean flag) migrate to version 1 on first read, so they
/// see the revised flow once; completing it stores the current version.
/// Mirrors Android `CURRENT_ONBOARDING_VERSION` (TokenStore.kt).
public enum OnboardingState {
    /// Legacy V1 boolean flag. Read only to migrate to the versioned flag.
    public static let legacyFlagKey = "de.eduflow.onboardingCompletedV1"
    /// Versioned onboarding flag (Int). `flagKey` is kept as the primary
    /// key name for existing callers; it now points at the versioned key.
    public static let flagKey = "de.eduflow.onboardingCompletedVersion"
    public static let versionKey = flagKey
    /// Current onboarding version (mirrors Android CURRENT_ONBOARDING_VERSION).
    public static let currentOnboardingVersion = 2
    /// Alias for `currentOnboardingVersion`.
    public static let currentVersion = Self.currentOnboardingVersion

    /// Migrates legacy V1 completion to versioned storage (idempotent).
    /// A stored versioned value always wins over the legacy flag; with
    /// neither present the install is new (version 0, nothing stored).
    @discardableResult
    public static func migrateLegacyFlagIfNeeded(in defaults: UserDefaults = .standard) -> Int {
        if defaults.object(forKey: versionKey) != nil {
            return defaults.integer(forKey: versionKey)
        }
        guard defaults.bool(forKey: legacyFlagKey) else { return 0 }
        defaults.set(1, forKey: versionKey) // V1 boolean counts as version 1.
        return 1
    }

    /// Completed onboarding version after migration (0 = never completed).
    public static func completedVersion(in defaults: UserDefaults = .standard) -> Int {
        migrateLegacyFlagIfNeeded(in: defaults)
    }

    public static var completed: Bool {
        isCompleted(in: .standard)
    }

    public static func isCompleted(in defaults: UserDefaults = .standard) -> Bool {
        completedVersion(in: defaults) >= currentOnboardingVersion
    }

    /// Marks the current onboarding version as completed. A higher
    /// already-stored version (e.g. from a newer build) is never downgraded.
    public static func complete(in defaults: UserDefaults = .standard) {
        defaults.set(max(completedVersion(in: defaults), currentOnboardingVersion), forKey: versionKey)
    }

    /// Resets the introduction for another run (developer "Run onboarding
    /// again"): clears both the versioned and the legacy flag, so no
    /// migration resurrects an older completion afterwards.
    public static func reset(in defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: versionKey)
        defaults.removeObject(forKey: legacyFlagKey)
    }

    public static func shouldShow(isLoggedIn: Bool, in defaults: UserDefaults = .standard) -> Bool {
        !isLoggedIn && !isCompleted(in: defaults)
    }

    /// Server-URL säubern wie die Login-Ansicht (leer → Default).
    public static func sanitizedBaseURL(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? TokenStore.defaultBaseURL : trimmed
    }
}

/// Übersetzungsstand einer Sprache aus dem String-Katalog (Zähler =
/// Keys mit eigenem Wert, Nenner = Keys mit Übersetzungsbedarf; Englisch
/// als Quelle zählt als vollständig). Per Skript aus
/// `mac/EduFlow/Resources/Localizable.xcstrings` erzeugt, siehe
/// `plaene/LOKALISIERUNG.md`.
public struct LocaleCoverage: Equatable, Sendable {
    public let code: String
    public let translated: Int
    public let total: Int
    public let percent: Int
}

/// Übersetzungsstand pro Sprache — NUR NOCH als Rückfall, wenn die
/// Bundle-Tabellen nicht lesbar sind (`AppLocalizations.coverage()`).
/// Der Normalfall misst den Katalog zur Laufzeit; diese Liste wird nicht
/// gepflegt und darf nicht als Anzeige dienen: sie lag zuvor deutlich
/// daneben (Afrikaans 97 % statt 0 %). Nach einem Crowdin-Sync neu
/// erzeugen, falls der Rückfall überhaupt noch gebraucht wird.
public let localeCoverage: [LocaleCoverage] = [
    LocaleCoverage(code: "af", translated: 2, total: 425, percent: 0),
    LocaleCoverage(code: "ar", translated: 330, total: 425, percent: 78),
    LocaleCoverage(code: "ca", translated: 2, total: 425, percent: 0),
    LocaleCoverage(code: "cs", translated: 369, total: 425, percent: 87),
    LocaleCoverage(code: "da", translated: 350, total: 425, percent: 82),
    LocaleCoverage(code: "de", translated: 425, total: 425, percent: 100),
    LocaleCoverage(code: "el", translated: 372, total: 425, percent: 88),
    LocaleCoverage(code: "en", translated: 425, total: 425, percent: 100),
    LocaleCoverage(code: "es", translated: 373, total: 425, percent: 88),
    LocaleCoverage(code: "fi", translated: 372, total: 425, percent: 88),
    LocaleCoverage(code: "fr", translated: 361, total: 425, percent: 85),
    LocaleCoverage(code: "he", translated: 2, total: 425, percent: 0),
    LocaleCoverage(code: "hu", translated: 2, total: 425, percent: 0),
    LocaleCoverage(code: "it", translated: 362, total: 425, percent: 85),
    LocaleCoverage(code: "ja", translated: 372, total: 425, percent: 88),
    LocaleCoverage(code: "ko", translated: 2, total: 425, percent: 0),
    LocaleCoverage(code: "nb", translated: 366, total: 425, percent: 86),
    LocaleCoverage(code: "nl", translated: 352, total: 425, percent: 83),
    LocaleCoverage(code: "pl", translated: 374, total: 425, percent: 88),
    LocaleCoverage(code: "pt", translated: 377, total: 425, percent: 89),
    LocaleCoverage(code: "pt-BR", translated: 377, total: 425, percent: 89),
    LocaleCoverage(code: "ro", translated: 367, total: 425, percent: 86),
    LocaleCoverage(code: "ru", translated: 380, total: 425, percent: 89),
    LocaleCoverage(code: "sr", translated: 2, total: 425, percent: 0),
    LocaleCoverage(code: "sv", translated: 357, total: 425, percent: 84),
    LocaleCoverage(code: "tr", translated: 2, total: 425, percent: 0),
    LocaleCoverage(code: "uk", translated: 375, total: 425, percent: 88),
    LocaleCoverage(code: "vi", translated: 2, total: 425, percent: 0),
    LocaleCoverage(code: "zh-Hans", translated: 374, total: 425, percent: 88),
    LocaleCoverage(code: "zh-Hant", translated: 2, total: 425, percent: 0),
]

/// App-Sprache als Override der Systemsprache (reine Logik, testbar).
///
/// Die Auswahl landet im System-Schlüssel `AppleLanguages` (wirksam ab dem
/// nächsten Start) und wird zusätzlich sofort im laufenden Prozess aktiv
/// (Bundle-Überlagerung + `appLanguageDidChange`, kein Neustart nötig).
/// `nil` heißt Systemsprache. Die Absicht steht zusätzlich unter eigenem
/// Schlüssel, weil `AppleLanguages` lesend immer auf die Systemsprache
/// zurückfällt und `nil` sonst nie unterscheidbar wäre.
public enum AppLanguage {
    private static let selectionKey = "de.eduflow.appLanguage"
    private static let systemKey = "AppleLanguages"

    /// Gespeicherte Wahl (`nil` = Systemsprache).
    public static var override: String? {
        UserDefaults.standard.string(forKey: selectionKey)
    }

    /// Wirksame Sprache: Override oder Systemsprache.
    public static var current: String {
        override ?? Locale.current.language.languageCode?.identifier ?? "en"
    }

    /// Sprachen aus dem String-Katalog (plus Systemsprache), sortiert.
    public static func available(excluding: Set<String> = []) -> [String] {
        let codes = Set(localeCoverage.map(\.code)).subtracting(excluding)
        return codes.sorted {
            nativeName($0).localizedCaseInsensitiveCompare(nativeName($1)) == .orderedAscending
        }
    }

    /// Eigenname der Sprache (`fr` → „français", Fallback: Code).
    public static func nativeName(_ code: String) -> String {
        Locale(identifier: code).localizedString(forIdentifier: code) ?? code
    }

    public static func set(_ code: String?) {
        if let code {
            UserDefaults.standard.set(code, forKey: selectionKey)
            UserDefaults.standard.set([code], forKey: systemKey)
        } else {
            UserDefaults.standard.removeObject(forKey: selectionKey)
            UserDefaults.standard.removeObject(forKey: systemKey)
        }
        // Sofort anwenden (laufender Prozess) + Ansichten neu rendern.
        BundleLanguageOverride.activate(code: code)
        NotificationCenter.default.post(name: .appLanguageDidChange, object: nil)
    }
}

/// Laufzeit-Erkennung der Katalog-Sprachen (reine Logik, testbar).
///
/// Liest die kompilierten `.strings`-Tabellen aus dem Bundle: Neue
/// Crowdin-Sprachen erscheinen damit automatisch — ohne Code-Änderung.
/// Kann eine Tabelle nicht gelesen werden, greift der Aufrufer auf die
/// statischen `localeCoverage`-Daten zurück.
public enum AppLocalizations {
    private static let table = "Localizable"
    private static let greetingKey = "onboarding_greeting"

    /// Zweibuchstabige Sprachcodes aus einer Bundle-Sprachliste filtern.
    public static func availableCodes(from localizations: [String]) -> [String] {
        localizations.filter {
            $0.range(of: "^[a-z]{2}$", options: .regularExpression) != nil
        }.sorted()
    }

    /// Sprachen mit lesbarer Tabelle aus dem Bundle.
    public static func availableCodes(in bundle: Bundle = .main) -> [String] {
        availableCodes(from: bundle.localizations).filter { table(for: $0, in: bundle) != nil }
    }

    /// `.strings`-Tabelle einer Sprache als Dict (nil wenn unlesbar).
    public static func table(for code: String, in bundle: Bundle = .main) -> [String: String]? {
        guard let url = bundle.url(forResource: table, withExtension: "strings", subdirectory: "\(code).lproj"),
              let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String] else {
            return nil
        }
        return plist
    }

    /// Begrüßung für eine Sprache (nil wenn unübersetzt).
    public static func greeting(for code: String, in bundle: Bundle = .main) -> String? {
        guard let value = table(for: code, in: bundle)?[greetingKey], !value.isEmpty else {
            return nil
        }
        return value
    }

    /// Begrüßungen für den Hallo-Zyklus (übersetzte zuerst via Bundle,
    /// Fallback wenn nichts lesbar ist).
    public static func greetings(fallback: [String], in bundle: Bundle = .main) -> [String] {
        let found = availableCodes(in: bundle).compactMap { greeting(for: $0, in: bundle) }
        return found.isEmpty ? fallback : found
    }

    /// Übersetzungsstand je Sprache aus den Tabellen (Nenner = Keys mit
    /// unterschiedlichem Deutsch/Englisch-Wert, Zähler = davon Keys mit
    /// eigenem Wert ungleich Englisch; Quelle zählt voll).
    public static func coverage(sourceCode: String = "en", in bundle: Bundle = .main) -> [LocaleCoverage] {
        guard let german = table(for: "de", in: bundle),
              let english = table(for: "en", in: bundle) else {
            return localeCoverage
        }
        let denominator = english.keys.filter { german[$0] != english[$0] }
        guard !denominator.isEmpty else { return localeCoverage }
        return availableCodes(in: bundle).map { code in
            if code == sourceCode {
                return LocaleCoverage(code: code, translated: denominator.count, total: denominator.count, percent: 100)
            }
            guard let target = table(for: code, in: bundle) else {
                return LocaleCoverage(code: code, translated: 0, total: denominator.count, percent: 0)
            }
            let done = denominator.filter { target[$0] != nil && target[$0] != english[$0] }
            let percent = Int((Double(done.count) / Double(denominator.count) * 100).rounded())
            return LocaleCoverage(code: code, translated: done.count, total: denominator.count, percent: percent)
        }
    }

    /// Zufallsreihenfolge ohne direkten Wiederholer am Rundenübergang.
    public static func shuffledCycle(count: Int, notStartingWith: Int?) -> [Int] {
        guard count > 0 else { return [] }
        var order = Array(0..<count).shuffled()
        if order.count > 1, let first = notStartingWith, order[0] == first {
            order.swapAt(0, 1)
        }
        return order
    }
}
