# Agent Setup

Setup version 0.1.0, profile monorepo, primary client opencode.

## What is installed

- `AGENTS.md` and nested instruction files (managed blocks)
- `.agents/skills/` — the single source of truth for skills
- `.opencode/` — reviewer and commands (OpenCode primary)
- `docs/agents/` — architecture, verification and evaluations
- `scripts/validate-agent-setup.mjs` and `.agent-setup-manifest.json`

## Ownership

Only files listed in the manifest are managed. Hand edits are preserved: update writes
a `<path>.agent-setup-new` proposal instead of overwriting them. Working data in
`.agent-setup/` is ignored except `project-profile.yaml`, which is committed so CI can
run `install --yes`.

## Commands

```sh
repo-agent-setup doctor .
repo-agent-setup update . --dry-run
repo-agent-setup update .
repo-agent-setup remove . --dry-run
```

## MCP servers

No MCP servers are configured. Use the Markdown docs in this repository.

Remote servers use OAuth; sign in through the client (`/mcps`). The CLI never asks for or stores credentials. Each documentation server has a Markdown fallback: use the project's own docs and the reference files in the skills when the server is unavailable.

## Changing the setup

Change the profile answers with `repo-agent-setup answer`, then regenerate. Never edit a managed block by hand without expecting a proposal on the next update.
