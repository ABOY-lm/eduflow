# Architecture

- apps/api
- apps/web
- packages
- android
- mac
- migration
- static/icons

## Boundaries

- android/
- mac/ and apps/web must never import each other; share only via packages/contracts; no feature may bypass the central ApiService/APIClient and TokenStore.
