import EduFlow
import Foundation
import Testing

/// Onboarding version tests (issue #23): legacy boolean flag migration,
/// versioned completion, and the developer reset. Each test uses an
/// isolated UserDefaults suite, so standard defaults are never touched.
@Suite struct OnboardingVersionTests {

    private func makeDefaults() -> (defaults: UserDefaults, suiteName: String)? {
        let suiteName = "de.eduflow.onboardingVersionTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else { return nil }
        defaults.removePersistentDomain(forName: suiteName)
        return (defaults, suiteName)
    }

    private func cleanUp(_ made: (defaults: UserDefaults, suiteName: String)) {
        made.defaults.removePersistentDomain(forName: made.suiteName)
    }

    private func seed(legacy: Bool?, version: Int?, in defaults: UserDefaults) {
        if let legacy {
            defaults.set(legacy, forKey: OnboardingState.legacyFlagKey)
        }
        if let version {
            defaults.set(version, forKey: OnboardingState.versionKey)
        }
    }

    @Test("Versioned key and current version mirror Android (2)")
    func keysAndCurrentVersion() {
        #expect(OnboardingState.legacyFlagKey == "de.eduflow.onboardingCompletedV1")
        #expect(OnboardingState.versionKey == "de.eduflow.onboardingCompletedVersion")
        #expect(OnboardingState.flagKey == OnboardingState.versionKey)
        #expect(OnboardingState.currentOnboardingVersion == 2)
        #expect(OnboardingState.currentVersion == OnboardingState.currentOnboardingVersion)
    }

    @Test("Migration matrix: legacy true/false/absent x versioned absent/0/1/2/future")
    func migrationMatrix() throws {
        let legacies: [Bool?] = [true, false, nil]
        let versions: [Int?] = [nil, 0, 1, 2, 99]
        for legacy in legacies {
            for version in versions {
                let made = try #require(makeDefaults())
                seed(legacy: legacy, version: version, in: made.defaults)
                // A stored versioned value wins; only a missing versioned
                // value migrates a completed legacy flag to version 1.
                let expected = version ?? (legacy == true ? 1 : 0)
                #expect(OnboardingState.completedVersion(in: made.defaults) == expected)
                #expect(OnboardingState.isCompleted(in: made.defaults) == (expected >= 2))
                #expect(OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults) == (expected < 2))
                #expect(!OnboardingState.shouldShow(isLoggedIn: true, in: made.defaults))
                if let version {
                    // Stored versioned value is left untouched (no downgrade).
                    #expect(made.defaults.object(forKey: OnboardingState.versionKey) != nil)
                    #expect(made.defaults.integer(forKey: OnboardingState.versionKey) == version)
                } else if legacy == true {
                    // Migration persists version 1 for the one revised run.
                    #expect(made.defaults.integer(forKey: OnboardingState.versionKey) == 1)
                } else {
                    // New user: nothing is stored by a mere read.
                    #expect(made.defaults.object(forKey: OnboardingState.versionKey) == nil)
                }
                cleanUp(made)
            }
        }
    }

    @Test("Legacy completed install migrates to 1, sees onboarding once, then is at 2")
    func legacyTrueShowsRevisedFlowOnce() throws {
        let made = try #require(makeDefaults())
        defer { cleanUp(made) }
        seed(legacy: true, version: nil, in: made.defaults)
        #expect(OnboardingState.migrateLegacyFlagIfNeeded(in: made.defaults) == 1)
        #expect(made.defaults.integer(forKey: OnboardingState.versionKey) == 1)
        #expect(OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
        OnboardingState.complete(in: made.defaults)
        #expect(made.defaults.integer(forKey: OnboardingState.versionKey) == 2)
        #expect(OnboardingState.isCompleted(in: made.defaults))
        #expect(!OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
        // A later read does not reset or re-show it.
        #expect(OnboardingState.completedVersion(in: made.defaults) == 2)
    }

    @Test("No flags means a new user: version 0 and onboarding shown")
    func newUserShowsOnboarding() throws {
        let made = try #require(makeDefaults())
        defer { cleanUp(made) }
        #expect(OnboardingState.completedVersion(in: made.defaults) == 0)
        #expect(made.defaults.object(forKey: OnboardingState.versionKey) == nil)
        #expect(!OnboardingState.isCompleted(in: made.defaults))
        #expect(OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
        #expect(!OnboardingState.shouldShow(isLoggedIn: true, in: made.defaults))
    }

    @Test("Completing stamps the current version and hides onboarding")
    func completionStampsCurrentVersion() throws {
        let made = try #require(makeDefaults())
        defer { cleanUp(made) }
        seed(legacy: nil, version: 1, in: made.defaults)
        #expect(OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
        OnboardingState.complete(in: made.defaults)
        #expect(made.defaults.integer(forKey: OnboardingState.versionKey) == OnboardingState.currentOnboardingVersion)
        #expect(!OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
        #expect(!OnboardingState.shouldShow(isLoggedIn: true, in: made.defaults))
    }

    @Test("Future stored version counts as completed and is not downgraded by reads")
    func futureVersionStaysCompleted() throws {
        let made = try #require(makeDefaults())
        defer { cleanUp(made) }
        seed(legacy: false, version: 99, in: made.defaults)
        #expect(OnboardingState.completedVersion(in: made.defaults) == 99)
        #expect(OnboardingState.isCompleted(in: made.defaults))
        #expect(!OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
        #expect(made.defaults.integer(forKey: OnboardingState.versionKey) == 99)
    }

    @Test("Developer reset clears versioned and legacy flags so onboarding shows again")
    func developerResetClearsBothKeys() throws {
        let made = try #require(makeDefaults())
        defer { cleanUp(made) }
        seed(legacy: true, version: 2, in: made.defaults)
        #expect(!OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
        OnboardingState.reset(in: made.defaults)
        #expect(made.defaults.object(forKey: OnboardingState.versionKey) == nil)
        #expect(made.defaults.object(forKey: OnboardingState.legacyFlagKey) == nil)
        // No migration resurrects completion from the legacy flag.
        #expect(OnboardingState.completedVersion(in: made.defaults) == 0)
        #expect(made.defaults.object(forKey: OnboardingState.versionKey) == nil)
        #expect(OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
        #expect(!OnboardingState.shouldShow(isLoggedIn: true, in: made.defaults))
        // Running it again completes at the current version.
        OnboardingState.complete(in: made.defaults)
        #expect(made.defaults.integer(forKey: OnboardingState.versionKey) == 2)
        #expect(!OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
    }

    @Test("Developer reset before any migration does not resurrect the legacy flag")
    func developerResetBeforeMigration() throws {
        let made = try #require(makeDefaults())
        defer { cleanUp(made) }
        seed(legacy: true, version: nil, in: made.defaults)
        OnboardingState.reset(in: made.defaults)
        #expect(OnboardingState.completedVersion(in: made.defaults) == 0)
        #expect(made.defaults.object(forKey: OnboardingState.versionKey) == nil)
        #expect(OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
    }

    @Test("Completing a future stored version never downgrades it")
    func completionNeverDowngradesFutureVersion() throws {
        let made = try #require(makeDefaults())
        defer { cleanUp(made) }
        seed(legacy: false, version: 99, in: made.defaults)
        OnboardingState.complete(in: made.defaults)
        #expect(made.defaults.integer(forKey: OnboardingState.versionKey) == 99)
        #expect(OnboardingState.isCompleted(in: made.defaults))
        #expect(!OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
    }

    @Test("Logged-in shouldShow check does not migrate yet; logged-out read migrates to 1")
    func loggedInCheckDoesNotMigrateYet() throws {
        let made = try #require(makeDefaults())
        defer { cleanUp(made) }
        seed(legacy: true, version: nil, in: made.defaults)
        // shouldShow short-circuits while logged in, so no migration write.
        #expect(!OnboardingState.shouldShow(isLoggedIn: true, in: made.defaults))
        #expect(made.defaults.object(forKey: OnboardingState.versionKey) == nil)
        #expect(made.defaults.bool(forKey: OnboardingState.legacyFlagKey))
        // The first logged-out completed-version read migrates to 1.
        #expect(OnboardingState.completedVersion(in: made.defaults) == 1)
        #expect(made.defaults.integer(forKey: OnboardingState.versionKey) == 1)
        #expect(OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults))
    }

    @Test("shouldShow never shows while logged in, regardless of version")
    func shouldShowLoggedInSemanticsUnchanged() throws {
        for version in [0, 1, 2, 99] {
            let made = try #require(makeDefaults())
            seed(legacy: nil, version: version, in: made.defaults)
            #expect(!OnboardingState.shouldShow(isLoggedIn: true, in: made.defaults))
            #expect(OnboardingState.shouldShow(isLoggedIn: false, in: made.defaults) == (version < 2))
            cleanUp(made)
        }
    }
}
