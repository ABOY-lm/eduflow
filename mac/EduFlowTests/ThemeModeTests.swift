import EduFlow
import Foundation
import SwiftUI
import Testing

/// Theme-mode tests (issue #8): pure persistence/default/fallback logic,
/// no UI or network. Uses an isolated UserDefaults suite per test.
@Suite struct ThemeModeTests {

    private func makeDefaults() -> (defaults: UserDefaults, suiteName: String)? {
        let suiteName = "de.eduflow.themeModeTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else { return nil }
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    @Test("Storage key is de.eduflow.themeMode")
    func storageKey() {
        #expect(ThemeMode.storageKey == "de.eduflow.themeMode")
    }

    @Test("Known raw values resolve to their modes")
    func resolveKnownValues() {
        #expect(ThemeMode.resolve(raw: "light") == .light)
        #expect(ThemeMode.resolve(raw: "dark") == .dark)
        #expect(ThemeMode.resolve(raw: "system") == .system)
    }

    @Test("Unknown, blank and missing values fall back to system")
    func resolveFallsBackToSystem() {
        #expect(ThemeMode.resolve(raw: nil) == .system)
        #expect(ThemeMode.resolve(raw: "") == .system)
        #expect(ThemeMode.resolve(raw: "   ") == .system)
        #expect(ThemeMode.resolve(raw: "neon") == .system)
        #expect(ThemeMode.resolve(raw: "sepia") == .system)
    }

    @Test("Resolution is whitespace and case tolerant")
    func resolveIsTolerant() {
        #expect(ThemeMode.resolve(raw: " Dark ") == .dark)
        #expect(ThemeMode.resolve(raw: "LIGHT") == .light)
        #expect(ThemeMode.resolve(raw: "\nSystem\n") == .system)
    }

    @Test("All cases are light, dark and system with unique ids")
    func allCases() {
        #expect(ThemeMode.allCases == [.light, .dark, .system])
        #expect(Set(ThemeMode.allCases.map(\.rawValue)) == ["light", "dark", "system"])
        #expect(Set(ThemeMode.allCases.map(\.id)).count == 3)
    }

    @Test("Preferred color scheme maps light/dark and nil for system")
    func preferredColorSchemeMapping() {
        #expect(ThemeMode.light.preferredColorScheme == .light)
        #expect(ThemeMode.dark.preferredColorScheme == .dark)
        #expect(ThemeMode.system.preferredColorScheme == nil)
    }

    @Test("Default is system when nothing is stored")
    func defaultIsSystem() throws {
        let made = try #require(makeDefaults())
        defer { made.defaults.removePersistentDomain(forName: made.suiteName) }
        #expect(ThemeMode.load(from: made.defaults) == .system)
    }

    @Test("Unknown stored value falls back to system on load")
    func unknownStoredValueFallsBack() throws {
        let made = try #require(makeDefaults())
        defer { made.defaults.removePersistentDomain(forName: made.suiteName) }
        made.defaults.set("neon", forKey: ThemeMode.storageKey)
        #expect(ThemeMode.load(from: made.defaults) == .system)
    }

    @Test("Save round-trips every mode through UserDefaults")
    func persistenceRoundtrip() throws {
        let made = try #require(makeDefaults())
        defer { made.defaults.removePersistentDomain(forName: made.suiteName) }
        for mode in ThemeMode.allCases {
            ThemeMode.save(mode, in: made.defaults)
            #expect(made.defaults.string(forKey: ThemeMode.storageKey) == mode.rawValue)
            #expect(ThemeMode.load(from: made.defaults) == mode)
        }
        // And switching back persists too (survives a later load/restart).
        ThemeMode.save(.dark, in: made.defaults)
        ThemeMode.save(.light, in: made.defaults)
        #expect(ThemeMode.load(from: made.defaults) == .light)
    }
}
