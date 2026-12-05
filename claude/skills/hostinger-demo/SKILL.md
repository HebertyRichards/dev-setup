---
name: hostinger-demo
description: Links a new project to the user's Hostinger account right after it is created - a private GitHub repository, an empty website on a free temporary *.hostingersite.com address through Hostinger's official MCP server, deployed from that repository on every push, migrations run by a cron job - kept out of Google and away from any real domain, then checks the live link (HTTPS, noindex, demo banner, .env and .git not reachable). Use when a new site or system was just started, when the user wants a demo, preview or staging link on Hostinger, or asks to connect Claude to Hostinger. Not for publishing on the client's real domain (php-hostinger-security covers that deploy).
---

# Hostinger demo

GitHub is the source of truth; the demo is a copy of one branch, served on a temporary address that nobody mistakes for the real site. Every change goes through a push, never through the hPanel file manager, so the demo can be recreated from the repository at any time.

## Connection (the dev-setup installs it)

The setup and the update install `@hostinger/mcp`, register only its hosting part as `hostinger-hosting` (no billing, domain purchase or DNS operations) and offer the GitHub and Hostinger logins. Check before starting:

```bash
claude mcp get hostinger-hosting   # registered?
gh auth status                     # GitHub logged in?
```

Missing piece: ask the user to run `update-windows.bat` (or `bash update-linux.sh`) and answer "s" to the logins, then restart Claude Code. Manual fallback: `pnpm add -g @hostinger/mcp`, `claude mcp add --scope user hostinger-hosting cmd /c hostinger-hosting-mcp` (Linux: `... hostinger-hosting hostinger-hosting-mcp`), `hostinger-api-mcp --login`, `gh auth login --web`. The Hostinger login is OAuth, saved outside every project; never use `HOSTINGER_API_TOKEN` (plain text in the Claude config). GitHub must also be connected once in hPanel (Websites, Manage, Advanced, Git): connect the organization that will own the projects and give it **All repositories**, so a new repository deploys at once.

The server has three tools: `search`, `execute`, `multi-execute`. Never guess parameters: `search` the operation name and use the schema it returns. Leave `execute` and `multi-execute` out of the permission allow-list, so each operation is shown before it runs.

## Workflow

Ask once, in plain words, before step 1: "Crio um repositório privado no GitHub e um site de demonstração num endereço temporário da sua conta Hostinger?" Steps 1 and 3 change things outside the computer.

1. **GitHub.** Run `secrets-guard` first. The repository goes to the organization that hPanel is connected to, never to the personal account: Hostinger only sees repositories of the GitHub account or organization connected in hPanel. Owner: `gh api user/orgs --jq ".[].login"`; one organization, use it and say so; several, ask once which one; none, use the personal account and warn that hPanel must be connected to it. Record the owner in `AGENTS.md`. No repository yet: `git init -b main`, a first commit (Conventional Commits, `chore: estrutura inicial`), then `gh repo create <org>/<project> --private --source . --push`. An existing repo: push the branch the demo follows (`main`, or `demo` when `main` will get unfinished work). An error about OAuth App access restrictions means the organization has not approved the GitHub CLI: an owner approves it once at `https://github.com/organizations/<org>/settings/oauth_application_policy`.
2. **Plan.** `hosting_websites_list` and `hosting_orders_list`: show which plan has a free website slot. Node.js apps need a Business or Cloud plan.
3. **Site.** `hosting_websites_create` with no `domain` and no `type`: an empty site on a free temporary subdomain, returned as `domain`. Poll `hosting_websites_list-setups` with that domain every 15 seconds until `status: completed` (other calls answer 404 or 409 before that).
4. **Deploy.** `hosting_deploy` with the repository and branch, `type` `static` (HTML or PHP) or `nodejs`. It deploys now and on every later push. It overwrites the site: only the empty site just created, or one the user names and confirms. "Repository ... was not found in your Git installation(s)" means the Hostinger GitHub App was given only some repositories; the GitHub CLI cannot change that (GitHub refuses it to non-App tokens). Send the user, once, to `https://github.com/organizations/<org>/settings/installations` → Hostinger → Configure → Repository access → **All repositories** → Save (an organization kept only for client sites loses nothing; every later project then deploys without this stop), and retry the deploy. Node.js: poll `hosting_get-deployment` until `completed` or `failed`, and show the failure analysis when it fails.
5. **Secrets and database** (only if the project has a backend):
   - Node.js: `hosting_databases_setup-website` creates the database and writes `DB_*` and `DATABASE_URL` into the app's environment; the password is never shown.
   - PHP: the MCP cannot write files, and the password must not pass through the chat. Guide the user in hPanel, one step at a time: Databases → create database and user (hPanel generates the password) → File Manager → folder `domains/<domain>` (the one that contains `public_html`) → new file `.env` with the lines of `.env.example`, `APP_URL=https://<domain>` and `APP_DEMO=1`. Then check `/health`.
6. **Migrations (PHP starter).** `hosting_cron-jobs_create` every 5 minutes: `php /home/<user>/domains/<domain>/public_html/tools/migrate.php` (`<user>` from `hosting_websites_list`). `migrate.php` does nothing when the database is up to date, takes a lock, and runs each seed once. After a push with a new migration, the change reaches the database within 5 minutes; `hosting_cron-jobs_output` shows the last run. The first admin needs a terminal: hPanel → SSH, `php tools/create-admin.php`; a site without an admin area skips it.
7. **Check the live link:**
   ```bash
   python scripts/demo_check.py https://<domain> --path /health --expose /app/bootstrap.php --expose /tools/migrate.php
   ```
   Fix every HIGH, push, check again. `--json` gives machine output.
8. **Record it** in the project's `AGENTS.md`: demo address, branch, cron job uid. Then send the link to the user.

## Rules

| Rule | Why |
|---|---|
| Never pass `domain` to `hosting_websites_create` for a demo | the real domain stays untouched until the owner signs |
| `APP_DEMO=1` (starter) or `noindex` meta, `robots.txt` Disallow and the demo banner until the contract | Google must not list the demo under the business's name; see `client-site-demos` |
| Never call `hosting_websites_delete`, `hosting_databases_delete`, `hosting_cron-jobs_delete`, `hosting_git_delete-auto-deployment-settings` or `hosting_php_update` unless the user names the site and confirms | permanent, or resets PHP extensions and options |
| No upload, file edit or deploy from a local folder or archive | GitHub stays the only source; a hand-made change is lost on the next push |
| Never put a password, token or `.env` value in a tool call, commit or chat | secrets only in hPanel or the app environment |
| Going live on the real domain is another job | `php-hostinger-security` (deploy reference) and `ship-gate`, with the owner's approval |

## Example

Request: "quero um site institucional para a Clínica Sorriso".

1. `project-init` grills and writes the PRD; the design system and the home page are built; `new_project.py` laid out the PHP backend.
2. User says yes to the question. `gh api user/orgs` lists one organization, `minha-agencia`: `gh repo create minha-agencia/clinica-sorriso --private --source . --push`.
3. `hosting_websites_create` → `lightblue-crane-482193.hostingersite.com`; setup `completed`.
4. `hosting_deploy` from `main`, `type: static`. The user creates the database and `.env` in hPanel, guided step by step; `/health` answers `{"status":"ok"}`.
5. Cron for `tools/migrate.php` created; its output shows `2 aplicada(s).`
6. `demo_check.py ... --path /health --expose /app/bootstrap.php` → `Result: PASS`. Link and cron uid go to `AGENTS.md`; the user gets the link.
