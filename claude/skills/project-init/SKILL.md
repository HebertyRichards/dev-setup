---
name: project-init
description: Sets up the agent and product docs of a project in any language - AGENTS.md (real commands with gates, what must never break, what the checks don't prove, definition of done), CLAUDE.md and optionally GEMINI.md that import it, docs/PRD.md (problem, requirements with acceptance criteria, release plan, out of scope, open decisions), CONTEXT.md as the domain glossary, and docs/adr/ for decisions with rejected alternatives - and checks them for generic advice, requirements without a reason or acceptance criteria, broken links, ids cited but not defined, and secrets. Starts a new project with a one-question-at-a-time kickoff grill. Use when the user starts a new site or system, asks to be grilled or interviewed about a new project, accepts the offer to document a repo that has no AGENTS.md or CLAUDE.md, or asks to document requirements, business rules or architecture decisions, or to record one decision as an ADR. Not for a quick question or a single loose file.
---

# Project init

Agents follow what is written down. Write only what they would get wrong without being told; everything generic is noise that hides the rules that matter. Each file has one job and points to the others by id (BR-NNN, ADR NNNN) instead of repeating them, so nothing drifts.

The templates are a base, not a copy: a landing page needs a short PRD and maybe no ADR; a system with payments and several agents needs every section. Delete sections that don't apply instead of filling them with filler.

## Workflow

1. **Product first (new project):** before any code, grill the user with [references/kickoff-grill.md](references/kickoff-grill.md): one question at a time with a recommended answer, in the order of its branches (problem, users, tenants, rules, money, personal data, login, first release, design, stack, hosting), writing each decision to its file as it settles, until its stop conditions hold. That fills `docs/PRD.md`. Skip only when the user says the PRD is already decided.
2. **Scan:** `python scripts/project_docs.py scan <project>` lists the stack, the real commands (package.json, composer.json, pyproject, Makefile...) and the docs that exist. It never opens `.env`.
3. **Create what is missing:** `python scripts/project_docs.py init <project>` (`--dry-run` first if unsure; `--gemini` when a second agent such as Gemini/Antigravity also works in the repo). It never overwrites. If `CLAUDE.md` or `GEMINI.md` exists without `@AGENTS.md`, ask the user before moving their shared rules to `AGENTS.md`.
4. **Fill every TODO with the user, one question at a time,** with a recommended answer for each:
   - `docs/PRD.md`: each requirement **BR-NNN** with **Rule** (with the numbers), **Why** (law, contract, owner decision, incident) and **Acceptance criteria** (observable, including the refused case). No file or function names: code and tests cite the BR id. Release plan with a status per step; refused ideas in "Out of scope" with the reason; undecided questions as D-NN.
   - `CONTEXT.md`: only the glossary - one word per concept, the words to avoid, and the name in the code when it differs. No numbers or limits; point to the BR.
   - `AGENTS.md`: what the project is and who decides what; the "What must never break" table (BR → server file that enforces it → test that covers it); what a green gate does not prove here (tests on SQLite, mocked APIs, deploy never tested); rules only this project has, each with its reason.
   - `CLAUDE.md` / `GEMINI.md`: only that agent's scope when there are two agents (who owns which folders, who reviews whose security) and its gate lines. Never copy AGENTS.md into them.
   - `docs/adr/`: decisions already made that meet the bar in `docs/adr/README.md` (contested, expensive or quiet to get wrong, settled) - usually hosting, database, authentication. Create each with `python scripts/project_docs.py adr <project> --title "<decision>"`: it takes the next number, fills [assets/adr.template.md](assets/adr.template.md) and adds the row to the index.
5. **Check:** `python scripts/project_docs.py check <project>` (`--json` for machine output). Fix every HIGH; remove MEDIUM generic lines instead of rewording them.
   Then follow the build order at the end of the grill file: design system, pages, backend from the starter, and `hostinger-demo` to link the project to Hostinger.
6. **Keep it alive:** a changed rule updates its BR in the same change; a new term goes in `CONTEXT.md`; a revisited decision gets `## Amendment (...)` appended to its ADR, never a new ADR and never an edit of the original text. `grill-with-docs` stress-tests a plan against these files.

## What goes where

| Content | Place |
|---|---|
| Commands (with gate), non-obvious layout, security invariants, what must never break, what checks don't prove, definition of done | `AGENTS.md` |
| One agent's scope and gate lines (skills, hooks) | `CLAUDE.md` / `GEMINI.md`, below `@AGENTS.md` |
| Problem, requirements with acceptance criteria, release plan, out of scope, constraints, open decisions | `docs/PRD.md` |
| Domain terms and the words to avoid | `CONTEXT.md` |
| Hard-to-reverse choices with rejected alternatives and how they fail | `docs/adr/NNNN-slug.md`, indexed in `docs/adr/README.md` |
| A conventional choice with no rejected alternative | a rule in `AGENTS.md`, not an ADR |
| Style preferences, anything a linter enforces, generic advice | nowhere |

## Example

Request: "start a booking system for a barbershop on Hostinger".

1. Questions fill the PRD: BR-001 "a slot takes one booking" (Why: double bookings lost customers; Acceptance: a second booking for the same barber and time is refused with a message); BR-002 "cancel up to 2 hours before"; out of scope, rejected: "online payment in the MVP" (the owner charges in the shop).
2. `scan` finds PHP + Composer; `init` creates `AGENTS.md`, `CLAUDE.md`, `CONTEXT.md`, `docs/PRD.md` and `docs/adr/README.md`.
3. `CONTEXT.md` gets **Booking** (avoid: reservation, appointment), **Slot**, **Barber**. `AGENTS.md` "What must never break": BR-001 → unique key on `(barber_id, starts_at)` → `tests/BookingTest.php`.
4. `adr . --title "MySQL on Hostinger shared hosting, no Redis"` creates ADR 0001 (rejected: a VPS with Redis - tempting for rate limit, ruled out by cost; consequence: rate limit lives in a DB table).
5. `check` prints `Result: PASS (0 high)`.

Commands:

```bash
python scripts/project_docs.py scan  .                 # stack, real commands, existing docs
python scripts/project_docs.py init  . --dry-run       # what would be created
python scripts/project_docs.py init  . [--gemini]      # create only what is missing
python scripts/project_docs.py check .                 # generic advice, TODO, BR without why or criteria, broken links and ids
python scripts/project_docs.py check --sample          # see it on built-in bad docs
python scripts/project_docs.py adr . --title "MySQL on Hostinger"   # next ADR, added to the index; --type business-rule|process
```
