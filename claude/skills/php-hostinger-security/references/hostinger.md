# Publishing PHP on Hostinger (shared and cloud plans)

Menu names in hPanel change over time; describe the step, then point to the menu by its purpose.

## Folder layout

```
/home/u123456789/domains/example.com/
├── .env              secrets (DB_*, API keys) — never inside public_html
├── storage/          circuit-breaker state, private files, logs
├── uploads/          private uploads served through PHP
└── public_html/      only what the browser may fetch
    ├── .htaccess     copy of assets/htaccess.txt
    ├── bootstrap.php
    └── index.php
```

`bootstrap.php` reads `__DIR__ . '/../.env'`. If a plan forces everything into public_html, keep `.env` there only with the `.htaccess` block below in place, and run the scanner (rule ENV-01) to confirm.

## hPanel checklist before going live

1. PHP version: the same branch used locally (8.4 by default in dev-setup), in the PHP configuration screen.
2. PHP options: `display_errors` off, `log_errors` on; extensions `pdo_mysql`, `mbstring`, `intl`, `fileinfo` enabled.
3. Database: create the database and user in the MySQL databases screen. Names get the account prefix (`u123456789_app`); the host is usually `localhost`. Put them in `.env`.
4. SSL: enable the free certificate, then force HTTPS (hPanel toggle or the `.htaccess` rule).
5. Upload `.htaccess` from `assets/htaccess.txt` to public_html.
6. Deploy with Git deployment or the File Manager. Never upload `.env`, `.git` or database dumps into public_html.
7. Cron jobs (for cleanup such as old `login_attempts`) live in the advanced section of hPanel.

## What shared hosting does not have, and what to use instead

| Need | Not available on shared plans | Use |
|---|---|---|
| Rate limiting | Redis, Nginx limits | the `login_attempts` table (recipes) plus a Cloudflare rate-limiting rule |
| Cache | Redis, Varnish | OPcache (on by default), LiteSpeed Cache, HTTP cache headers, Cloudflare for static files |
| Load balancing | multiple servers | not needed at this size; a VPS or cloud plan when it is |
| Background jobs | queues, workers | hPanel cron hitting a PHP script outside public_html |

Do not suggest CQRS, microservices or a load balancer for a single shared-hosting site: they add code the owner cannot maintain and buy nothing at this scale.

## Cloudflare in front (optional, free plan)

- SSL mode "Full (strict)". "Flexible" plus the HTTPS redirect causes a redirect loop.
- Turn on the WAF managed rules available on the plan and one rate-limiting rule for `/login.php`.
- Cache static assets only; never cache pages behind login.

## Node.js on Hostinger

Node apps run differently (managed Node app or VPS). This skill covers PHP; for Node use `senior-backend` with the same rules (prepared statements, escaping, CSRF, sessions, timeouts).
