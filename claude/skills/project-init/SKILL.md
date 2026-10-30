---
name: project-init
description: Sets up the agent and decision docs of a project in any language - AGENTS.md (real commands, rules not visible in the code, definition of done), a CLAUDE.md that imports it, CONTEXT.md for business rules and the domain glossary, and docs/adr/ for decisions with real trade-offs - and checks them for generic advice, rules without a reason, rules enforced only in the front-end and secrets. Use when the user starts a new site or system, accepts the offer to document a repo that has no AGENTS.md or CLAUDE.md, or asks to document business rules or architecture decisions, or to record one decision as an ADR. Not for a quick question or a single loose file.
---

# Project init

Agents follow what is written down. Write only what they would get wrong without being told; everything generic is noise that hides the rules that matter.

## Workflow

1. **Scan:** `python scripts/project_docs.py scan <project>` lists the stack, the real commands (from package.json, composer.json, pyproject, Makefile...) and the docs that exist. It never opens `.env`.
2. **Create what is missing:** `python scripts/project_docs.py init <project>` (`--dry-run` first if unsure). It never overwrites. If a `CLAUDE.md` already exists without `@AGENTS.md`, ask the user before moving its shared rules to `AGENTS.md`.
3. **Fill every TODO with the user, one question at a time,** with a recommended answer for each:
   - `AGENTS.md`: what the project is, what must never break, constraints only this project has (hosting limits, partner contracts, laws).
   - `CONTEXT.md`: each business rule with **Rule**, **Why** (law, contract, owner decision) and **Enforced in** (a server file or database constraint, never only the front-end); the terms of the business with the words to avoid.
   - `docs/adr/`: decisions already made that meet the three criteria in ADR 0001 (hard to reverse, surprising, real trade-off) - usually hosting, database, authentication. Create each new record with `python scripts/project_docs.py adr <project> --title "<decision>"`: it takes the next number and fills [assets/adr.template.md](assets/adr.template.md).
4. **Check:** `python scripts/project_docs.py check <project>` (`--json` for machine output). Fix every HIGH; remove MEDIUM generic lines instead of rewording them.
5. **Keep it alive:** when a business rule changes, update `CONTEXT.md` in the same change; when a decision qualifies, add an ADR with the `adr` command. `grill-with-docs` stress-tests a plan against these files.

## What goes where

| Content | Place |
|---|---|
| Commands, layout that is not obvious, security invariants, definition of done | `AGENTS.md` |
| Claude-only notes (skills, hooks) | `CLAUDE.md`, below `@AGENTS.md` |
| Business rules and domain terms | `CONTEXT.md` |
| Hard-to-reverse choices with alternatives and trade-offs (software or business) | `docs/adr/NNNN-slug.md` |
| Style preferences, anything a linter enforces, generic advice ("clean code", "prefer X over Y" with no reason) | nowhere |

## Example

Request: "start the docs for this Laravel shop on Hostinger".

1. `scan` finds PHP (Laravel), `composer install`, `php artisan serve`, `php artisan test`.
2. `init` creates `AGENTS.md`, `CLAUDE.md`, `CONTEXT.md` and `docs/adr/0001-record-decisions-with-trade-offs.md`.
3. Questions fill in: BR-001 "refund within 7 days" (Why: consumer code art. 49; Enforced in: `app/Services/RefundService.php`); ADR 0002 "MySQL on Hostinger shared hosting, no Redis" with the trade-off (cheap and managed vs. no cache server, so rate limit lives in a DB table).
4. `check` prints `Result: PASS (0 high)`.

Commands:

```bash
python scripts/project_docs.py scan  .            # stack, real commands, existing docs
python scripts/project_docs.py init  . --dry-run  # what would be created
python scripts/project_docs.py init  .            # create only what is missing
python scripts/project_docs.py check .            # generic advice, TODO, rules without why, ADRs without trade-offs
python scripts/project_docs.py check --sample     # see it on built-in bad docs
python scripts/project_docs.py adr . --title "MySQL on Hostinger"   # next ADR (0002-mysql-on-hostinger.md); --type business-rule|process
```
