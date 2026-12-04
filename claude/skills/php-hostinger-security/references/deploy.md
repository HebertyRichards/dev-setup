# Deploying a PHP site to Hostinger with Git

Use this for the first publish of a PHP project, for moving a site that was uploaded by hand to Git, and for a 403 or an exposed `app/`/`.env` after a Git deploy.

**Default: import the repository with hPanel's Git screen.** **Fallback: GitHub Actions pushing over SSH**, when the default cannot work (table below). Do not start with the fallback; switch only when one of its reasons applies, and tell the user which one.

## Default: hPanel Git import

1. hPanel → Git: repository URL, branch `main`, install path empty (= `public_html`, which must be empty on the first deploy; move the old files aside first and take a database backup).
2. Private repository: hPanel shows an SSH key; add it to the GitHub repo as a read-only **Deploy key**.
3. Auto-deploy: turn it on in the same screen and add the webhook URL it shows to GitHub → Settings → Webhooks. Every push to `main` then updates the site.
4. **Layout:** hPanel puts the whole repository inside `public_html`. A project with `app/`, `database/`, `tools/` next to its `public_html/` folder needs [../assets/htaccess-repo-root.txt](../assets/htaccess-repo-root.txt) committed as `.htaccess` at the repo root: it serves every URL from the project's `public_html/`, so the internal folders return 404. Without it: **403 on the whole site** (no `index.php` at the web root) and the internals exposed.
5. **`.env`:** never in the repo. Create it above the web root (`~/domains/<domain>/.env`, `chmod 600`) and make the bootstrap read it from there (`dirname(__DIR__, 2) . '/.env'` when the bootstrap is in `app/`), so it is not inside `public_html`.
6. **Migrations:** hPanel only copies files. After a deploy that adds a migration, back up the database and run it over SSH (`cd ~/domains/<domain>/public_html && php tools/migrar.php`), right away: code that uses a new column breaks until the migration runs.
7. Check after the first deploy: `/` returns 200; `/.env`, `/.git/config`, `/app/...` do not.

## Fallback: when to switch to GitHub Actions over SSH

| Reason | Why the default fails |
|---|---|
| "Deploy keys: Disabled by <org>" on a private repo | hPanel cannot read the repository |
| the site keeps returning 403 or exposing internals with the root `.htaccess` | the server ignores the rewrite (check `/` and `/app/...` again) |
| the owner wants a database backup and migrations on every deploy, with a check that the site opened | hPanel only copies files |

The fallback keeps the repo **outside** the web root and needs SSH plus one GitHub secret (about 10 minutes more the first time). The sections below are for the fallback.

## Fallback: server layout (code outside the web root)

```
~/domains/<domain>/
├── site/                 the Git repository (checked-out files)
│   ├── .env              secrets, chmod 600, in .gitignore, never committed
│   ├── app/  database/  tools/
│   └── public_html/      only what the browser may fetch
└── public_html -> site/public_html   symlink: the web root is the repo's public folder
```

The repo keeps `public_html/` as its web folder, the same as locally, so no path changes between machines.

## Fallback: one-time setup

Ask before each step that touches the live site, and take a database backup first (phpMyAdmin export or the backup script below).

1. **Server repo** (SSH into the account):
   ```bash
   cd ~/domains/<domain>
   git init -b main site && git -C site config receive.denyCurrentBranch updateInstead
   ```
   `updateInstead` makes a `git push` update the files on the spot, and refuses the push if someone edited a file directly on the server (nothing is overwritten silently).
2. **First push from the PC** (local `~/.ssh/config` with a `Host` for the account):
   ```bash
   git remote add hostinger <host-alias>:domains/<domain>/site
   git push hostinger main
   ```
3. **Secrets:** create `site/.env` on the server with the hPanel database values (`nano`, then `chmod 600 .env`). Never send it through Git, chat or CI.
4. **Switch the web root** (this is the moment the live site changes):
   ```bash
   cd ~/domains/<domain>
   mv public_html public_html_antigo && ln -s site/public_html public_html
   ```
   Check `/` returns 200 and `/.env`, `/.git/config`, `/app/...` do not. Roll back with `rm public_html && mv public_html_antigo public_html`. Delete `public_html_antigo` only after the owner confirms.
5. **Database:** run the migrations (`php tools/migrar.php` or the project's command). An existing database that predates migrations needs a baseline (mark the first migrations as applied when their tables exist) instead of re-running them.

## Fallback: auto-deploy with GitHub Actions

1. **Deploy key** (on the PC, never printed):
   ```bash
   ssh-keygen -t ed25519 -N "" -C github-actions-deploy-<project> -f ~/.ssh/github_actions_deploy
   ```
   Append the public key to the server's `~/.ssh/authorized_keys` with `no-port-forwarding,no-agent-forwarding,no-X11-forwarding,no-pty ` in front of it. Keys added this way are not listed in hPanel; editing SSH keys in hPanel may rewrite the file and drop it (the deploy then fails with `Permission denied`).
2. **Host key:** `ssh-keyscan -p 65002 -t ed25519 <ip>` and compare the fingerprint with the one shown on your own first SSH login before pinning it in the workflow.
3. **GitHub:** Settings → Environments → `production`, deployment branches limited to `main`; environment secret `HOSTINGER_SSH_KEY` = the private key. Copy it without showing it: PowerShell `Get-Content $HOME\.ssh\github_actions_deploy -Raw | Set-Clipboard`, Linux `xclip -sel clip < ~/.ssh/github_actions_deploy`.
4. **Workflow:** copy [../assets/deploy.yml](../assets/deploy.yml) to `.github/workflows/deploy.yml` and [../assets/backup-db.sh](../assets/backup-db.sh) to `tools/backup-db.sh`; fill the `TODO` values. Order: PHP lint → database backup → `git push` to the server → migrations → smoke test (pages 200, internals not 200).
5. Push to `main` and watch the Actions tab. Delete the local private key only after a green run (GitHub keeps the only other copy).

## Errors seen in practice

| Symptom | Cause | Fix |
|---|---|---|
| 403 on the whole site after hPanel Git deploy | the repo root landed in `public_html`, which has no `index.php` | the root `.htaccess` (default), or the fallback layout |
| "Deploy keys: Disabled by <org>" | organization policy | the fallback: Actions pushing over SSH (the server never reads GitHub) |
| `Load key ".../deploy": error in libcrypto` | the secret is not a valid key: pasted with Windows line endings, truncated, or the `.pub` was pasted | the workflow strips `\r` and checks the key with `ssh-keygen -y`; generate a new pair if the private key is gone |
| `Permission denied (publickey,password)` with a valid key | public key missing from `authorized_keys` (hPanel rewrote it) | append it again |
| push refused: "working tree has local changes" | a file was edited on the server | commit that change in the repo or `git -C site checkout -- <file>` on the server after review |
| `mysqldump`: "using password: NO" | shared hosting ignores `MYSQL_PWD` | credentials in a temporary `--defaults-extra-file` (the backup asset) |
| `php -r` with `passthru`/`exec` does nothing | disabled on shared hosting | write files with PHP and run the binary from bash |
| prices or settings reset after deploy | a seed that inserts default rows on every run | seeds run once as a migration and use `INSERT ... WHERE NOT EXISTS` / `INSERT IGNORE` |
| site breaks right after deploy | code using a new column arrived before the migration | migrations run in the same job, right after the push |

## Rules

- In the fallback, the backup runs before the push, so a failed backup stops the deploy before anything changes.
- Schema changes are numbered migration files recorded in a `schema_migrations` table; a migration that ran anywhere is never edited, a fix is a new one.
- One deploy at a time (`concurrency` without cancel): never cancel a job in the middle of a migration.
- The workflow never prints secrets, never `cat`s `.env`, and removes the key from the runner at the end.
