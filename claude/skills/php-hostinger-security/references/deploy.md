# Deploying a PHP site to Hostinger with Git (auto-deploy on push to main)

Use this for the first publish of a PHP project, for moving a site that was uploaded by hand to Git, and for a 403 or an exposed `app/`/`.env` after a Git deploy. Commands assume shared or cloud hosting with SSH (hPanel: enable SSH access; the port is usually 65002).

## Pick the method

| Method | Use when | Why not always |
|---|---|---|
| **GitHub Actions → SSH → `git push` to the server** (recommended) | always works, also when the GitHub organization disables deploy keys; runs backup, migrations and a smoke test on every deploy | needs SSH and one secret in GitHub |
| hPanel "Git" deployment | public repo, or a private repo whose org allows deploy keys, **and** a project with nothing outside `public_html` | it clones the whole repo **into** `public_html`: a repo with `app/`, `database/`, `.git` next to `public_html/` returns **403** (no `index.php` at the web root) and exposes the internals; no backup, no migrations |
| File Manager / FTP | a one-off static page | no history, easy to upload `.env` or forget a file |

## Server layout (code outside the web root)

```
~/domains/<domain>/
├── site/                 the Git repository (checked-out files)
│   ├── .env              secrets, chmod 600, in .gitignore, never committed
│   ├── app/  database/  tools/
│   └── public_html/      only what the browser may fetch
└── public_html -> site/public_html   symlink: the web root is the repo's public folder
```

The repo keeps `public_html/` as its web folder, the same as locally, so no path changes between machines.

## One-time setup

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

## Auto-deploy with GitHub Actions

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
| 403 on the whole site after hPanel Git deploy | the repo root landed in `public_html`, which has no `index.php` | the layout above |
| "Deploy keys: Disabled by <org>" | organization policy | Actions pushing over SSH (no key on the server side is needed to read GitHub) |
| `Load key ".../deploy": error in libcrypto` | the secret is not a valid key: pasted with Windows line endings, truncated, or the `.pub` was pasted | the workflow strips `\r` and checks the key with `ssh-keygen -y`; generate a new pair if the private key is gone |
| `Permission denied (publickey,password)` with a valid key | public key missing from `authorized_keys` (hPanel rewrote it) | append it again |
| push refused: "working tree has local changes" | a file was edited on the server | commit that change in the repo or `git -C site checkout -- <file>` on the server after review |
| `mysqldump`: "using password: NO" | shared hosting ignores `MYSQL_PWD` | credentials in a temporary `--defaults-extra-file` (the backup asset) |
| `php -r` with `passthru`/`exec` does nothing | disabled on shared hosting | write files with PHP and run the binary from bash |
| prices or settings reset after deploy | a seed that inserts default rows on every run | seeds run once as a migration and use `INSERT ... WHERE NOT EXISTS` / `INSERT IGNORE` |
| site breaks right after deploy | code using a new column arrived before the migration | migrations run in the same job, right after the push |

## Rules

- Schema changes are numbered migration files recorded in a `schema_migrations` table; a migration that ran anywhere is never edited, a fix is a new one.
- The backup runs before the push, so a failed backup stops the deploy before anything changes.
- One deploy at a time (`concurrency` without cancel): never cancel a job in the middle of a migration.
- The workflow never prints secrets, never `cat`s `.env`, and removes the key from the runner at the end.
