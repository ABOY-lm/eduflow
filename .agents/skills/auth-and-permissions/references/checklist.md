# Checklist

- canonical command: `npm test`
- contract: site/assets/javascripts/bundle.d7400e89.min.js (events)
- boundary: android/
- boundary: mac/ and apps/web must never import each other; share only via packages/contracts; no feature may bypass the central ApiService/APIClient and TokenStore.
