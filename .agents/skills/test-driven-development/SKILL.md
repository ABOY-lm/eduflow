---
name: test-driven-development
description: Use when implementing a change in apps/api that needs a failing test first in eduflow-typescript-migration, apps/api, apps/web
---

# Test Driven Development

## Core Principle

If the test was not seen failing, it does not prove the fix.

## When to Use

- Adding a behavior or fixing a bug
- Refactoring code with tests


## When Not to Use

- Pure configuration or documentation
- A throwaway prototype


## Workflow

1. Write one minimal test for the desired behavior.
2. Run npm test and watch it fail for the expected reason.
3. Write the smallest implementation that makes it pass.
4. Run npm test again and confirm a clean suite.


## Quick Reference

- canonical check: `npm test`
- red then green
- one behavior per test


## Common Mistakes

- Writing code before the test
- Testing implementation instead of behavior


## Stop Conditions

- Stop if the test passes before the change
- Stop if the suite is not clean


## References

- [checklist.md](references/checklist.md)

