---
name: auth-and-permissions
description: Use when working on auth and permissions in apps/api in eduflow-typescript-migration, apps/api, apps/web
---

# Auth And Permissions

## Core Principle

Keep the change in the smallest owning module and prove it with project evidence.

## When to Use

- The task touches apps/api
- A change could cross a package or platform boundary


## When Not to Use

- The task is unrelated to this domain
- The user only wants a general explanation


## Workflow

1. Read `AGENTS.md` and the current files in apps/api.
2. Check the declared boundary rules before editing: android/.
3. Make the smallest change that satisfies the request.
4. Run `npm test` and read the output.


## Quick Reference

- canonical check: `npm test`
- known contract: site/assets/javascripts/bundle.d7400e89.min.js (events)
- ownership: apps/api


## Common Mistakes

- Inventing a command that is not in the manifest
- Assuming a file exists without reading it


## Stop Conditions

- Stop when the change leaves the owning module and ask before crossing a boundary
- Stop when evidence is missing


## References

- [checklist.md](references/checklist.md)

