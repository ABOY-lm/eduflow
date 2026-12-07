---
name: security-review
description: Use when reviewing auth, permissions or sensitive data in apps/api (Bearer tokens for /api/v1 plus short-lived download tokens. Two-step 2FA: auth/login can return 2fa_required with a pending_token, exchanged at auth/2fa for a full token; pending tokens expire after 10 minutes. Login rate limit is 20 requests per IP per 10 minutes. A 401 from an invalid/expired token or EduPage 2FA requirement returns the user to login.) in eduflow-typescript-migration, apps/api, apps/web
---

# Security Review

## Core Principle

Treat permissions and destructive actions as security boundaries, not details.

## When to Use

- A change touches auth, roles, credentials or destructive actions


## When Not to Use

- The task is unrelated to this domain
- The user only wants a general explanation


## Workflow

1. Locate the ownership and permission check near apps/api.
2. Verify no credential is written to a file.
3. Run `npm test` with a focused security test.


## Quick Reference

- auth: Bearer tokens for /api/v1 plus short-lived download tokens. Two-step 2FA: auth/login can return 2fa_required with a pending_token, exchanged at auth/2fa for a full token; pending tokens expire after 10 minutes. Login rate limit is 20 requests per IP per 10 minutes. A 401 from an invalid/expired token or EduPage 2FA requirement returns the user to login.
- no credentials in generated files


## Common Mistakes

- Inventing a command that is not in the manifest
- Assuming a file exists without reading it


## Stop Conditions

- Stop when the change leaves the owning module and ask before crossing a boundary
- Stop when evidence is missing


## References

- [checklist.md](references/checklist.md)

