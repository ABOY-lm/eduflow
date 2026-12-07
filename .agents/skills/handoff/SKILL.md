---
name: handoff
description: Use when handing work in apps/api to a fresh session or another agent in eduflow-typescript-migration, apps/api, apps/web
---

# Handoff

## Core Principle

A handoff carries intent and decisions, not duplicated files.

## When to Use

- Context is near its limit
- Work moves to a new session or worktree


## When Not to Use

- The session will continue in place
- A short answer suffices


## Workflow

1. Write a compact handoff document: purpose, decisions, open questions.
2. List suggested skills and pointers to existing artifacts.
3. Name the canonical check: `npm test`.
4. Keep it short enough to paste into a fresh session.


## Quick Reference

- purpose and decisions
- suggested skills
- artifact pointers


## Common Mistakes

- Copying whole files into the handoff
- Omitting unresolved questions


## Stop Conditions

- Stop when the next step is not named


## References

- [checklist.md](references/checklist.md)

