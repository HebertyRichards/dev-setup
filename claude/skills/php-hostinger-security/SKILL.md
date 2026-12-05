---
name: php-hostinger-security
description: Writes and reviews secure PHP backends for sites hosted on Hostinger - PDO prepared statements, escaped output, CSRF, owner and tenant checks (IDOR/BOLA), field allow-lists against mass assignment and parameter tampering, password_hash logins, safe password reset, hardened sessions, login throttling without Redis, fail-closed checks, safe redirects, SSRF-safe URL fetching, uploads, security headers (CSP, clickjacking), no-store cache for logged-in pages, CORS, .htaccess, secrets outside public_html, composer audit, and N+1-free queries. Use when PHP code handles user input or sensitive actions - forms that save data, login, sign-up or password reset, sessions, SQL with user data, file upload, payments, permissions, multi-tenant data, redirects, fetching URLs or calling an external API - or when publishing PHP on Hostinger, setting up Git or GitHub Actions auto-deploy to Hostinger, fixing a 403 after a Git deploy, or asked for a PHP security review. Not needed for text, layout or CSS-only changes.
---

# PHP backend security on Hostinger

The person asking may not read code. The code must be secure as written, and the scanner checks it before you report it as done. Explain results to them plainly, in their language.

## New project: start from the starter

`python scripts/new_project.py <folder> --dry-run`, then without `--dry-run`. It copies [assets/starter](assets/starter) (never overwrites) and writes both `.htaccess` files. What it already brings, tested:

| Piece | Where | Rule it enforces |
|---|---|---|
| Routes, each with its middleware | `app/routes.php` | one list to review; `csrf` on every POST, `auth` on private pages, `rate:N,S` on public forms |
| Controller → Service → Repository | `app/Http/Controllers`, `app/Services`, `app/Repositories` | business rules in services, all SQL in repositories (prepared, named columns) |
| Schemas | `app/Schemas` | allow-list + validation per form; extra fields are dropped (mass assignment) |
| Auth | `Services/AuthService.php`, `Middleware/Auth.php` | PHP session (no JWT, see below), generic error, 5 tries per account and 20 per IP in 15 min, `session_version` logs out other devices |
| Password policy | `Schemas/PasswordPolicy.php` | 8+ chars, upper, lower, digit, special; at most 72 bytes (bcrypt) |
| External APIs | `Services/HttpClient.php` + `CircuitBreaker.php` | HTTPS, timeouts, 2 retries, breaker per service, null = fallback (deny for access checks) |
| Health check | `GET /health` | 200 or 503 with `database: ok/fail`, no details |
| Demo mode | `APP_DEMO` in `.env` (default 1) | noindex meta + `X-Robots-Tag`, `robots.txt` Disallow, demo banner, until set to 0 |
| Database | `database/migrations`, `database/seeds`, `tools/migrate.php` | numbered migrations once each; seeds once each, then the file may be deleted; first admin by `tools/create-admin.php` (password typed, never in a seed) |
| Secrets | `.env` in the folder above the repo on Hostinger | `Env.php` reads values whole (`parse_ini_file` cuts at `;`); missing key = app stops |

**Why sessions and not JWT:** a JWT is readable by anyone who holds it (only signed, not encrypted), cannot be revoked before it expires (logout and "log out other devices" stop working) and, kept in `localStorage`, is stolen by any XSS. A session id is random, lives in an HttpOnly cookie and dies on the server at logout. Use a JWT only when another app (mobile, another domain) calls the API: access token of 15 minutes signed with a 32+ byte secret from `.env`, no personal data in the payload, refresh token random and stored as a hash so it can be revoked.

## Workflow

1. Before writing, open the matching recipe in [references/php-recipes.md](references/php-recipes.md) and reuse that pattern instead of inventing a new one.
2. Write the code following the rules below.
3. Scan the project: `python scripts/php_security_scanner.py <project-folder>` (`--json` for machine output).
4. Fix every CRITICAL and HIGH. If a finding is a false positive, say why and end the line with `// scan-ok: reason`.
5. Re-run until it prints `Result: PASS`. Review each MEDIUM.
6. Check what the scanner cannot see (list below), then publish with [references/hostinger.md](references/hostinger.md). First publish, Git or auto-deploy: [references/deploy.md](references/deploy.md) (default hPanel Git import with `assets/htaccess-repo-root.txt`; fallback GitHub Actions with `assets/deploy.yml` and `assets/backup-db.sh`).

## Rules

| Topic | Always | Never |
|---|---|---|
| SQL | `prepare()` + `execute([...])` with `?` or `:name` | variables or `$_GET`/`$_POST` inside the SQL string |
| Output | `<?= e($value) ?>` (htmlspecialchars, ENT_QUOTES, UTF-8) | printing user or database data raw |
| Forms | CSRF token on every POST, checked with `hash_equals` | state changes through GET |
| Passwords | `password_hash()` / `password_verify()` | md5, sha1, home-made crypto |
| Sessions | cookie `secure`, `httponly`, `samesite`; `session_regenerate_id(true)` on login | session id in URLs |
| Login | attempt limit per IP + e-mail (database table) | unlimited attempts |
| Authorization (IDOR/BOLA) | every query for user data filters by owner: `WHERE id = ? AND user_id = ?`; not found or not yours = 404 | trusting an id from the URL |
| Tenants | multi-company data also filters by `tenant_id` from the session, in reads, writes, reports and exports | a tenant id from the request, a query without the tenant filter |
| Fields (mass assignment) | an allow-list of the fields each form may change | `execute($_POST)`, looping over `$_POST` to build SQL |
| Prices and roles (tampering) | price, total, discount, role, status and owner computed on the server | values taken from the form or hidden fields |
| Password reset | `random_bytes` token, stored as a hash, single use, expires in 30 min, link built from `APP_URL` | `uniqid`/`rand` tokens, links built from `HTTP_HOST` |
| Security checks (fail closed) | an error in a login, permission, CSRF or payment check denies the request | `catch` that returns `true` or lets the request through |
| Redirects | internal paths only (`safe_redirect()`), or a fixed list of domains | `Location:` with a URL from the user (open redirect) |
| URLs from users (SSRF) | `safe_fetch()`: HTTPS, allow-listed host, public IP, no redirects | `curl`/`file_get_contents` on a user URL (open proxy) |
| Uploads | real type via `finfo`, size cap, generated name, stored outside public_html | the original file name or extension |
| Secrets | `.env` above `public_html`, read with `parse_ini_file` | passwords or keys in code or in Git |
| Errors | `display_errors = 0`, `log_errors = 1`, generic message to the visitor, no `X-Powered-By` | stack traces or versions on screen |
| Headers | CSP with `frame-ancestors 'none'`, `X-Frame-Options: DENY`, `nosniff`, HSTS (the `.htaccess` asset) | pages that can be framed (clickjacking) |
| Cache | `Cache-Control: private, no-store` on pages with logged-in data | Cloudflare/LiteSpeed caching pages behind login (cache poisoning, data leak) |
| CORS | `Access-Control-Allow-Origin` from a fixed list | `*` or the echoed `Origin` with cookies |
| API answers (data leak) | the columns the page needs, listed in the SELECT | `SELECT *` sent as JSON, password hashes, other users' data |
| Dependencies | `composer.lock` in Git, `composer audit` before publishing | packages from URLs, `*` versions |
| External APIs | connect + total timeout, at most 2 retries with backoff, a fallback answer (never for access decisions) | calls without timeout |
| Queries in loops | one JOIN or `WHERE id IN (...)` | a query per item (N+1) |

## What the scanner cannot see

The scanner flags likely spots (AUTHZ-01, MASS-02, FAIL-01, SSRF-02 are hints to review), but it cannot prove these:

- Authorization: can this user, in this tenant, see or change this record? Read every query that takes an id from the request, and test with two users from different tenants.
- Business rules: prices, discounts, stock and status changes must be recomputed on the server, never taken from the form.
- Fail closed: in every login, permission and payment check, follow what happens on an exception or timeout.
- Configuration on the server: HTTPS, PHP version, `display_errors` and Cloudflare cache rules in hPanel (see the Hostinger reference).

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
