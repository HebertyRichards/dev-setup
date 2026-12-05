# Kickoff grill (new site or system)

Interview before any code. One question per turn, each with a recommended answer and its reason; the user may answer "ok". Ask in the user's language. Skip a question the code or an existing doc already answers, and say where the answer came from. Walk the branches in this order, because later answers depend on earlier ones.

Write as you go, the way `grill-with-docs` does: a term settled goes to `CONTEXT.md` at once, a hard-to-reverse choice becomes an ADR (`project_docs.py adr`) at once, a rule becomes a BR in `docs/PRD.md`. Nothing waits for the end of the interview.

| # | Branch | Question | Default to recommend | Goes to |
|---|---|---|---|---|
| 1 | Problem | What goes wrong today without this site/system, and for whom? | (no default: the answer drives everything) | PRD problem |
| 2 | Users | Who uses it, and what can each one see and do? | visitor + one admin | PRD users, roles |
| 3 | Tenants | Will more than one business share this same system? | no; yes means `tenant_id` everywhere from the first table | ADR if yes |
| 4 | Rules | Which rules have numbers (limits, deadlines, prices, hours)? Why each one? What happens when someone breaks it? | ask for the refused case of each | BR-NNN with Why and Acceptance |
| 5 | Money | Does money change hands through the site? | not in the first release (pay in person, or a payment link) | BR or Out of scope |
| 6 | Personal data | Which personal data is collected, who sees it, how long it is kept, how a person asks to delete it (LGPD)? | name and phone only, deleted on request | BR |
| 7 | Login | Who needs to log in, and who creates the accounts? | only the admin, by `tools/create-admin.php`; no public sign-up; PHP session (JWT only if another app calls the API); password with 8+ characters, upper, lower, digit and special | BR, `php-hostinger-security` |
| 8 | First release | What is the smallest version the owner would use next week? What is left out, and why? | one page + the main action (book, order, contact) | PRD release plan, Out of scope |
| 9 | Design | Is there a design already (Figma, layout, logo, colors, a site they like)? | yes: follow it and list the improvements proposed (contrast, mobile, hierarchy); no: propose one direction from the business itself, not a template | `DESIGN.md` via `impeccable`, ADR if the brand is fixed |
| 10 | Content | After delivery, who changes texts, prices and photos? | the owner, in an admin page, for what changes monthly | BR |
| 11 | Integrations | WhatsApp, maps, e-mail, payment, other system? | WhatsApp link and Hostinger SMTP; no API in release 1 | BR, timeouts and fallback |
| 12 | Stack | PHP or Node? | PHP 8.4 + MariaDB on shared hosting; Node only for realtime or a JS app (Business or Cloud plan) | ADR |
| 13 | Hosting | Which Hostinger plan, and is there a domain already? | demo on a temporary address first (`hostinger-demo`), real domain only after sign-off | ADR, AGENTS.md |
| 14 | Done | How will the owner check that it works? | the acceptance criteria of BR-001..N, run on the demo link | PRD acceptance |

## When to stop

- Every rule has a number, a Why and an acceptance criterion with the refused case.
- Stack and hosting are decided (or written as open decisions D-NN with who decides and by when).
- The first release fits in one sentence.

Then summarise the decisions in one short list, ask for a final "ok", and finish `docs/PRD.md`. For a stress test of a plan against docs that already exist, use `grill-with-docs` instead.

## After the grill (build order)

1. Design system first: tokens and components (`impeccable`, `ui-design-system`), checked with `a11y-audit`. No page before it.
2. Pages on top of it, mobile first (`mobile-first-design`).
3. Backend from the starter: PHP `php-hostinger-security/scripts/new_project.py`; Node follows the same layers (routes, middleware, services, repositories, schemas, `/health`, migrations) with `senior-backend` section 10.
4. Link it to Hostinger: `hostinger-demo` (private GitHub repo, demo site, deploy on push).
