---
name: verification
description: Use when checking a change in apps/api: canonical npm test, CI parity and evidence in eduflow-typescript-migration, apps/api, apps/web
---

# Verification

## Core Principle

A check counts only when its output was read; never claim more than was verified.

## When to Use

- Before handing a change back
- When a reviewer asks for test evidence


## When Not to Use

- The user only wants a plan or an explanation
- A broad suite was explicitly requested


## Workflow

1. Identify the smallest check covering the change.
2. Run `npm test` or the focused command; read the output.
3. Compare with CI: android/.
4. Record evidence and state what was not verified.


## Quick Reference

- canonical: `npm test`
- do not run broad suites by default
- evidence: command output


## Common Mistakes

- Claiming a pass without output
- Running every test by default
- Treating a type check as a behavior check


## Stop Conditions

- Stop if the check fails and report it
- Stop if required evidence cannot be produced


## References

- [checklist.md](references/checklist.md)

