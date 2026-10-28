---
name: secrets-guard
description: Keeps credentials out of Git and out of the conversation in any project - checks with git which secret files (.env, keys, certificates, cloud credentials, wp-config.php, tokens, database dumps) are ignored, tracked or were ever committed, finds keys written in code and secret variables exposed to the browser, fixes .gitignore and writes .env.example from the names the code uses, without ever opening .env or printing a value. Use before the first commit, before every push or deploy, when adding an API key or password, when creating .gitignore, or when a secret may have leaked.
---

# Secrets guard

A secret is safe only if it never reaches Git, the browser or a chat. Deleting it later does not undo a leak: once committed or pasted, it must be replaced.

## Rules for the agent

- **Never open, print or summarise `.env`** or any file the check lists as a secret file. Work with variable names only.
- Never ask the user to paste a secret. If one appears in the conversation, do not repeat it; tell the user to rotate it.
- Secrets live in environment variables read **on the server**. Variables prefixed `NEXT_PUBLIC_`, `VITE_`, `REACT_APP_` (and similar) are bundled into the JavaScript every visitor downloads.
- On Hostinger: `.env` above `public_html` for PHP (see `php-hostinger-security`); the hPanel environment variables for Node.js apps.

## Workflow

1. **Check:** `python scripts/secrets_guard.py check <project>` (`--json` for machine output). It asks git which secret files are ignored, tracked or in the history, probes the `.gitignore` with the usual names, and scans the files that would be committed for written-in keys. Every line shown has its values hidden.
2. **Fix what is safe to automate:** `python scripts/secrets_guard.py fix <project>` adds the missing rules to `.gitignore` (keeping `!.env.example`) and creates or completes `.env.example` with the variable names the code reads, without values. Running it twice changes nothing.
3. **CRITICAL or HISTORY (a secret was committed):** tell the user, then in this order:
   1. Rotate: create a new key or password at the provider and revoke the old one.
   2. `git rm --cached <file>` and commit, with the user's approval.
   3. Rewriting history (`git filter-repo`) is optional and only after rotation; it needs the user's explicit decision, because it changes every clone.
4. **HARDCODED:** move the value to an environment variable read on the server, and rotate it if it was ever committed. A fake value in a test may get `secrets-ok` on the same line (`gitleaks:allow` and `pragma: allowlist secret` also work).
5. **PUBLIC-ENV:** rename the variable without the public prefix, use it only on the server, and have the browser call your own API.
6. **Check again** until `Result: PASS`. Run it before every commit that touches configuration and before every deploy.

## What it reports

| Rule | Severity | Meaning |
|---|---|---|
| TRACKED | CRITICAL | a secret file is in Git (database dumps: HIGH) |
| HISTORY | HIGH | a secret file was committed in the past |
| NOT-IGNORED | HIGH | a secret file would go in with the next `git add .` |
| HARDCODED | HIGH | key, token, password or connection string written in a committed file |
| PUBLIC-ENV | HIGH | a secret-looking variable with a browser-exposed prefix |
| EXAMPLE-VALUE | HIGH | `.env.example` holds a real-looking value |
| BASELINE / EXAMPLE-IGNORED | MEDIUM | `.gitignore` does not cover the usual secret names, or hides `.env.example` |
| NO-GIT | MEDIUM | not a Git repository yet: run `git init` and check again |

## Example

Request: "add the Mercado Pago key to the checkout".

1. `check` before starting: `Result: PASS`.
2. The key goes to `.env` as `MP_ACCESS_TOKEN` (the user fills it in), read with `getenv('MP_ACCESS_TOKEN')` in the PHP endpoint, never in the JavaScript.
3. `fix` adds `MP_ACCESS_TOKEN=` to `.env.example`.
4. `check` again: `Result: PASS`, then commit.

Commands:

```bash
python scripts/secrets_guard.py check .           # report; exit 1 on CRITICAL or HIGH
python scripts/secrets_guard.py fix .             # .gitignore rules + .env.example (names only)
python scripts/secrets_guard.py check --sample    # see it on a built-in leaky project
```
