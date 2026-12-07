# Verification

## Canonical commands

- `npm install` — install (safe for agents)
- `npm build` — build (safe for agents)
- `npm test` — test (safe for agents)
- `npm typecheck` — typecheck (safe for agents)
- `npm test -- <file>` — testFocused (safe for agents)


## CI parity

- CI runs only Android and macOS checks: scripts/check-version.sh
- then Gradle :app:assembleDebug :app:testDebugUnitTest (offline fake ApiService) in android-ci.yml
- and xcodebuild test with URL stubs and ad-hoc signing in macos-ci.yml. There is no API or web CI workflow; npm test/typecheck are local-only.


## Evidence

- Paste actual build/test/typecheck command output; for UI changes show a screenshot or rendered preview (before/after where relevant); never claim success without evidence.


Run the focused command that covers the change. Do not run broad suites, Docker builds or end-to-end tests by default. A check counts as passed only when its output was read; state honestly what was not verified.
