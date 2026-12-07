# Architecture

A local, multi-platform dashboard that aggregates EduPage school data for web, Android and macOS.

## Areas

`apps/api` — owner: backend; NestJS JSON API and EduPage/fake providers
`apps/web` — owner: web; Next.js web application
`packages` — owner: shared; TypeScript contracts shared across clients
`android` — owner: android; Kotlin/Compose Android app
`mac` — owner: macos; SwiftUI macOS app
`migration` — owner: release; installer scripts and migration docs
`static/icons` — owner: design; source application icon


## Dependency rules

- android/
- mac/ and apps/web must never import each other; share only via packages/contracts; no feature may bypass the central ApiService/APIClient and TokenStore.


## Contracts

- `site/assets/javascripts/bundle.d7400e89.min.js` (events): Event bus


Changing a package boundary requires a matching update to `AGENTS.md` and `codebase-context`.
