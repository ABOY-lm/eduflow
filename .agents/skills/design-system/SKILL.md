---
name: design-system
description: Use when capturing or designing the UI system in apps/api: colors, contrast, typography, components in eduflow-typescript-migration, apps/api, apps/web
---

# Design System

## Core Principle

A design is either read from evidence or approved by the user; never guessed.

## When to Use

- An existing project needs its design documented
- A new UI needs colors, contrast and components decided


## When Not to Use

- The task is backend-only with no UI
- The user wants a one-line style tweak


## Workflow

1. First read docs/agents/DESIGN.md; if it already exists, treat it as the source of truth and preserve user edits — never overwrite it.
2. Existing project: read theme files, CSS variables, Tailwind config and components; collect file:line evidence.
3. New project: ask one question at a time about purpose, audience, colors, contrast target (WCAG AA/AAA), typography, spacing, radius, motion, components, features, responsive and accessibility.
4. Show mockups (text sketches or an HTML preview), then ask me one question at a time about the design; do not end the turn and wait for me to write a message.
5. Keep asking until the design is approved in the conversation, then update or create docs/agents/DESIGN.md with tokens, contrast pairs, type/spacing scales, components, states, breakpoints, a11y checks, decisions and open questions.


## Quick Reference

- existing: read and cite
- new: ask then mock up
- DESIGN.md is source of truth


## Common Mistakes

- Guessing colors without evidence
- Writing DESIGN.md before mockups are approved
- Overwriting user design decisions


## Stop Conditions

- Stop when evidence is missing and mark it as an assumption
- Stop until the user approves the mockups


## References

- [design-checklist.md](references/design-checklist.md)
- [checklist.md](references/checklist.md)

