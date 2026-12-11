# Development

Work on your own branch off `main`. Tests run offline (fake provider / fake clients / URL stubs) — never with real credentials.

## Checks (must stay green)

```sh
npm run typecheck   # all packages (contracts, api, web)
npm test            # API: Jest, offline with fake provider
cd android && <GRADLE-DIST>/gradle-8.7/bin/gradle :app:assembleDebug :app:testDebugUnitTest
cd mac && xcodebuild -project "EduFlow Mac.xcodeproj" -scheme "EduFlow Mac" -destination 'platform=macOS' test
```

## Conventions

- **Identity**: commits via the GitHub account only — no real names or local machine paths (`/Users/<name>/…`, hostnames) in commits or tracked files. Never commit build/output folders (`build/`, `.gradle/`, `DerivedData/`, `xcuserdata/`) or secrets (`.env*`, `.cache/`, DB/vault access).
- **Strings**: UI text lives in the platform source files so Crowdin can translate it — web → `apps/web/messages/en.json` via `t()`, backend → `apps/api/src/messages/en.json` via `t()`, Android → `values/strings.xml` via `stringResource`, macOS → `Localizable.xcstrings` (English source, `developmentRegion = en`; `NSLocalizedString` for dynamic spots). English is source and fallback everywhere; German is one catalog among many. `code` vocabulary, status/type values and routes stay stable and are never translated.
- **macOS notifications**: local polling only — every 15 minutes while the app runs and the user is logged in, no push and no background service. Per-category toggles (messages, homework, grades; default on) live in Settings; permission is requested on first enable or first scheduler start, the denied state links to System Settings, and baselines advance silently while permission is denied or a category is disabled so re-enabling does not replay old items. Tapping a notification opens the matching screen.
- **macOS settings parity**: theme mode (light/dark/system), profile/school card from `/me`, debounced weather-city search (`/wetter/suche`), local-cache count/size display with clear, devices refresh (button/pull/Cmd+R) with a current-session marker (server flag or token-hash match, else an explicit notice), and Android-style server-URL normalization in Settings and onboarding with invalid input rejected.
- **Backend**: additive routes are fine as long as existing responses and DTOs stay compatible. New backend dependencies need justification.
- **Publishing**: docs in `docs/` sync to GitBook via Git Sync (`gitbook-docs.yaml`, space `eduflow`).
