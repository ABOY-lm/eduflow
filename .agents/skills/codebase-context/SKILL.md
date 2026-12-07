---
name: codebase-context
description: Use when locating code, choosing a package boundary, or checking apps/api before adding a helper in eduflow-typescript-migration, apps/api, apps/web
---

# Codebase Context

## Core Principle

Orient from the current checkout; repository facts override memory.

## When to Use

- Before editing in apps/api
- When a task crosses modules, contracts or platform boundaries


## When Not to Use

- The task is unrelated to this domain
- The user only wants a general explanation


## Workflow

1. Read `AGENTS.md` and the nearest manifest for apps/api.
2. Reuse existing public entrypoints; search for a helper before adding one.
3. Read [architecture.md](references/architecture.md) when crossing a module boundary.
4. Re-check paths and commands before documenting them.


## Quick Reference

- areas: apps/api, apps/web, packages, android, mac, migration, static/icons
- contracts: site/assets/javascripts/bundle.d7400e89.min.js (events)
- boundaries: android/, mac/ and apps/web must never import each other; share only via packages/contracts; no feature may bypass the central ApiService/APIClient and TokenStore.


## Common Mistakes

- Inventing a command that is not in the manifest
- Assuming a file exists without reading it


## Stop Conditions

- Stop when the change leaves the owning module and ask before crossing a boundary
- Stop when evidence is missing


## References

- [architecture.md](references/architecture.md)
- [common.md](references/common.md)

