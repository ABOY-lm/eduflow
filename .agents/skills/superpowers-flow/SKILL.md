---
name: superpowers-flow
description: Use when running a multi-step development flow in apps/api: brainstorm, plan, implement, review in eduflow-typescript-migration, apps/api, apps/web
---

# Superpowers Flow

## Core Principle

Use the local Superpowers workflow skills; do not clone external repositories.

## When to Use

- A task spans planning, implementation and review
- Multiple agents or worktrees are involved


## When Not to Use

- A single small edit
- The user asked for a direct change


## Workflow

1. Use the locally installed `brainstorming` skill to refine the idea.
2. Use `writing-plans` for the approved design, with exact files and checks.
3. After the plan, ask me one question at a time until it is confirmed; do not end the turn waiting for a message.
4. Implement with `test-driven-development`.
5. Use `requesting-code-review` and the read-only `reviewer` agent before merging.


## Quick Reference

- local skills only
- brainstorm → plan → TDD → review
- no external clone


## Common Mistakes

- Cloning the tool repository for skills
- Skipping the plan on a multi-step task


## Stop Conditions

- Stop if a required local skill is unavailable
- Stop when review finds a Critical issue


## References

- [checklist.md](references/checklist.md)

