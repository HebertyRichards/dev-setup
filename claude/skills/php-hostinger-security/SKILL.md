---
name: php-hostinger-security
description: Writes and reviews secure PHP backends for sites hosted on Hostinger - PDO prepared statements, escaped output, CSRF, password_hash logins, hardened sessions, login throttling without Redis, safe uploads, .htaccess, secrets outside public_html, external calls with timeout/retry/fallback, and N+1-free queries. Use when the request involves PHP code, forms, login or sign-up, MySQL/MariaDB, file upload, calling an external API, or publishing PHP on Hostinger, and before calling any PHP backend done.
---

# PHP backend security on Hostinger

The person asking may not read code. The code must be secure as written, and the scanner checks it before you report it as done. Explain results to them plainly, in their language.

## Workflow

1. Before writing, open the matching recipe in [references/php-recipes.md](references/php-recipes.md) and reuse that pattern instead of inventing a new one.
2. Write the code following the rules below.
3. Scan the project: `python scripts/php_security_scanner.py <project-folder>` (`--json` for machine output).
4. Fix every CRITICAL and HIGH. If a finding is a false positive, say why and end the line with `// scan-ok: reason`.
5. Re-run until it prints `Result: PASS`. Review each MEDIUM.
6. Check what the scanner cannot see (list below), then publish with [references/hostinger.md](references/hostinger.md).

## Rules

| Topic | Always | Never |
|---|---|---|
| SQL | `prepare()` + `execute([...])` with `?` or `:name` | variables or `$_GET`/`$_POST` inside the SQL string |
| Output | `<?= e($value) ?>` (htmlspecialchars, ENT_QUOTES, UTF-8) | printing user or database data raw |
| Forms | CSRF token on every POST, checked with `hash_equals` | state changes through GET |
| Passwords | `password_hash()` / `password_verify()` | md5, sha1, home-made crypto |
| Sessions | cookie `secure`, `httponly`, `samesite`; `session_regenerate_id(true)` on login | session id in URLs |
| Login | attempt limit per IP + e-mail (database table) | unlimited attempts |
| Authorization | every query for user data filters by owner: `WHERE id = ? AND user_id = ?` | trusting an id from the URL |
| Uploads | real type via `finfo`, size cap, generated name, stored outside public_html | the original file name or extension |
| Secrets | `.env` above `public_html`, read with `parse_ini_file` | passwords or keys in code or in Git |
| Errors | `display_errors = 0`, `log_errors = 1`, generic message to the visitor | stack traces on screen |
| External APIs | connect + total timeout, at most 2 retries with backoff, a fallback answer | calls without timeout |
| Queries in loops | one JOIN or `WHERE id IN (...)` | a query per item (N+1) |

## What the scanner cannot see

- Authorization: can this user see this record? Read every query that takes an id from the request.
- Business rules: prices, discounts, stock and status changes must be recomputed on the server, never taken from the form.
- Configuration on the server: HTTPS, PHP version and `display_errors` in hPanel (see the Hostinger reference).

## Example

Request: "build the admin login".

1. Recipes used: Session, CSRF, Login, Login throttling, Escaping.
2. Write `login.php` and `logout.php` with `csrf_check()`, `password_verify()`, `session_regenerate_id(true)` and the attempts table.
3. `python scripts/php_security_scanner.py .` prints `Result: PASS (0 critical, 0 high)`.
4. Tell the user what is protected (wrong passwords are throttled, the form cannot be submitted from another site) and what they must do in hPanel (enable SSL).

Commands:

```bash
python scripts/php_security_scanner.py .            # scan the project, fix every CRITICAL and HIGH
python scripts/php_security_scanner.py . --json     # machine-readable output
python scripts/php_security_scanner.py --sample     # see it on a built-in vulnerable project
```
