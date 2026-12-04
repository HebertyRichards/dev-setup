#!/usr/bin/env python3
"""project_docs.py - set up and check AGENTS.md, CLAUDE.md, GEMINI.md, CONTEXT.md, docs/PRD.md and docs/adr/.

Stdlib only. Never opens .env files (it only notes whether .env.example exists).

  python project_docs.py scan  <project>            # stack, real commands, existing docs
  python project_docs.py init  <project> [--dry-run] [--gemini]
                                                     # create only the missing files, never overwrite
  python project_docs.py check <project> [--json]    # lint the docs
  python project_docs.py check --sample              # check a built-in set of bad docs
  python project_docs.py adr   <project> --title "MySQL on Hostinger" [--type software|business-rule|process] [--dry-run]
                                                     # next numbered ADR, added to the docs/adr/README.md index

check looks for: missing AGENTS.md or agent files that don't import it, generic advice ("clean code",
"prefer X over Y" with no reason), TODO left, requirements without a reason or acceptance criteria,
code paths in the PRD, ADRs without rejected alternatives or consequences, ADRs missing from the index,
broken relative links, BR/ADR ids cited but not defined, and secrets written in the docs (shown masked).

Exit: 0 = done / PASS; 1 = check BLOCKED (a HIGH finding); 2 = usage error.
"""
import argparse
import datetime
import json
import os
import re
import sys
import tempfile
import unicodedata

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(errors="replace")

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "..", "assets")
SEVERITIES = ("HIGH", "MEDIUM", "LOW")

# script name -> purpose shown in AGENTS.md (order = order in the Commands section)
PURPOSES = [
    ("Dev server", ("dev", "start", "serve", "watch")),
    ("Test", ("test", "tests", "spec")),
    ("Lint", ("lint", "check")),
    ("Type check", ("typecheck", "type-check", "types", "tsc")),
    ("Format", ("format", "fmt", "prettier")),
    ("Build", ("build", "compile")),
    ("Migrate", ("migrate", "migration", "db:migrate")),
]
DONE_PURPOSES = ("Test", "Lint", "Type check", "Build")
ADR_FILE = re.compile(r"(\d{4})-[a-z0-9]+(?:-[a-z0-9]+)*\.md")
ADR_EXTRA = ("README.md", "TEMPLATE.md")   # allowed in docs/adr/ besides the numbered records


def read(path):
    try:
        with open(path, encoding="utf-8-sig", errors="replace") as fh:
            return fh.read()
    except OSError:
        return None


def load_json(path):
    text = read(path)
    try:
        return json.loads(text) if text else None
    except ValueError:
        return None


def purpose_of(name):
    for label, names in PURPOSES:
        if name.lower() in names:
            return label
    return None


def scan(root):
    """Facts for AGENTS.md. Every command comes from a manifest; nothing is guessed."""
    exists = lambda *p: os.path.exists(os.path.join(root, *p))
    stack, commands = [], []   # commands: (purpose, command, source)

    pkg = load_json(os.path.join(root, "package.json"))
    if pkg is not None:
        if exists("pnpm-lock.yaml"):
            pm, install, run = "pnpm", "pnpm install", "pnpm {}"
        elif exists("yarn.lock"):
            pm, install, run = "yarn", "yarn install", "yarn {}"
        elif exists("bun.lockb") or exists("bun.lock"):
            pm, install, run = "bun", "bun install", "bun run {}"
        else:
            pm, install = "npm", "npm ci" if exists("package-lock.json") else "npm install"
            run = "npm run {}"
        deps = {**(pkg.get("dependencies") or {}), **(pkg.get("devDependencies") or {})}
        framework = next((f for f in ("next", "nuxt", "@sveltejs/kit", "astro", "react", "vue", "express",
                                      "fastify", "@nestjs/core", "hono") if f in deps), None)
        stack.append("Node.js (%s)%s" % (pm, " + " + framework if framework else ""))
        commands.append(("Install", install, "package.json"))
        for name in (pkg.get("scripts") or {}):
            label = purpose_of(name)
            if label:
                commands.append((label, run.format(name), "package.json"))

    composer = load_json(os.path.join(root, "composer.json"))
    if composer is not None:
        laravel = exists("artisan")
        stack.append("PHP" + (" (Laravel)" if laravel else ""))
        commands.append(("Install", "composer install", "composer.json"))
        for name in (composer.get("scripts") or {}):
            label = purpose_of(name)
            if label:
                commands.append((label, "composer " + name, "composer.json"))
        if laravel:
            commands += [("Dev server", "php artisan serve", "artisan"), ("Test", "php artisan test", "artisan"),
                         ("Migrate", "php artisan migrate", "artisan")]
    elif any(n.endswith(".php") for n in os.listdir(root)):
        stack.append("PHP (no Composer)")

    pyproject = read(os.path.join(root, "pyproject.toml"))
    if pyproject is not None or exists("requirements.txt"):
        stack.append("Python")
        if exists("requirements.txt"):
            commands.append(("Install", "pip install -r requirements.txt", "requirements.txt"))
        elif pyproject:
            commands.append(("Install", "pip install -e .", "pyproject.toml"))
        if (pyproject and "[tool.pytest" in pyproject) or exists("pytest.ini"):
            commands.append(("Test", "pytest", "pyproject.toml / pytest.ini"))
        if pyproject and "[tool.ruff" in pyproject:
            commands.append(("Lint", "ruff check .", "pyproject.toml"))
        if exists("manage.py"):
            commands.append(("Dev server", "python manage.py runserver", "manage.py"))

    for manifest, name, cmds in (
        ("go.mod", "Go", [("Build", "go build ./..."), ("Test", "go test ./...")]),
        ("Cargo.toml", "Rust", [("Build", "cargo build"), ("Test", "cargo test")]),
        ("Gemfile", "Ruby", [("Install", "bundle install")]),
        ("pom.xml", "Java (Maven)", [("Test", "mvn test"), ("Build", "mvn package")]),
        ("build.gradle", "Java/Kotlin (Gradle)", [("Test", "./gradlew test"), ("Build", "./gradlew build")]),
        ("build.gradle.kts", "Kotlin (Gradle)", [("Test", "./gradlew test"), ("Build", "./gradlew build")]),
    ):
        if exists(manifest):
            stack.append(name)
            commands += [(p, c, manifest) for p, c in cmds]

    makefile = read(os.path.join(root, "Makefile"))
    if makefile:
        for name in re.findall(r"^([A-Za-z][\w-]*)\s*:(?!=)", makefile, re.M):
            label = purpose_of(name)
            if label:
                commands.append((label, "make " + name, "Makefile"))
    for compose in ("compose.yaml", "compose.yml", "docker-compose.yml", "docker-compose.yaml"):
        if exists(compose):
            commands.append(("Containers", "docker compose up", compose))
            break

    seen, unique = set(), []
    for item in commands:
        if item[1] not in seen:
            seen.add(item[1])
            unique.append(item)
    order = {"Install": -1, "Containers": 99, **{label: i for i, (label, _) in enumerate(PURPOSES)}}
    unique.sort(key=lambda c: order.get(c[0], 50))

    adr_dir = os.path.join(root, "docs", "adr")
    docs = {
        "AGENTS.md": exists("AGENTS.md"), "CLAUDE.md": exists("CLAUDE.md") or exists(".claude", "CLAUDE.md"),
        "GEMINI.md": exists("GEMINI.md"),
        "CONTEXT.md": exists("CONTEXT.md") or exists("CONTEXT-MAP.md"), "README.md": exists("README.md"),
        "docs/PRD.md": exists("docs", "PRD.md"),
        "docs/adr": len([n for n in os.listdir(adr_dir) if ADR_FILE.fullmatch(n)]) if os.path.isdir(adr_dir) else 0,
        "docs/adr/README.md": exists("docs", "adr", "README.md"),
        ".env.example": exists(".env.example"),
    }
    return {"stack": stack, "commands": unique, "docs": docs,
            "name": os.path.basename(os.path.abspath(root)) or "Project"}


def render_commands(facts):
    lines = ["| What | Command | Gate |", "|---|---|---|"]
    if facts["docs"][".env.example"]:
        lines.append("| Setup | copy `.env.example` to `.env` and fill in the values (never commit `.env`) | |")
    lines += ["| %s | `%s` | %s |" % (purpose, cmd, "yes" if purpose in DONE_PURPOSES else "")
              for purpose, cmd, _ in facts["commands"]]
    if not facts["commands"]:
        lines.append("| TODO | how to install, run, test and build | |")
    return "\n".join(lines)


def render_done(facts):
    cmds = ["`%s`" % c for p, c, _ in facts["commands"] if p in DONE_PURPOSES]
    return (", ".join(cmds) + " pass.") if cmds else "TODO: the commands that must pass before a change is done."


def template(name, values):
    text = read(os.path.join(ASSETS, name))
    return re.sub(r"\{\{(\w+)\}\}", lambda m: values.get(m.group(1), m.group(0)), text)


def init(root, dry_run, gemini=False):
    facts = scan(root)
    values = {"STACK": ", ".join(facts["stack"]) or "TODO: language, framework, database, hosting",
              "COMMANDS": render_commands(facts), "DONE": render_done(facts),
              "PROJECT_NAME": facts["name"], "DATE": datetime.date.today().isoformat()}
    plan, notes = [], []
    if not facts["docs"]["AGENTS.md"]:
        plan.append(("AGENTS.md", template("AGENTS.template.md", values)))
    if not facts["docs"]["CLAUDE.md"]:
        plan.append(("CLAUDE.md", template("CLAUDE.template.md", values)))
    else:
        claude = read(os.path.join(root, "CLAUDE.md")) or read(os.path.join(root, ".claude", "CLAUDE.md")) or ""
        if "@AGENTS.md" not in claude:
            notes.append("CLAUDE.md already exists and does not import AGENTS.md. Ask the user before changing it: "
                         "move the rules every agent needs into AGENTS.md and put @AGENTS.md on its first line.")
    if gemini and not facts["docs"]["GEMINI.md"]:
        plan.append(("GEMINI.md", template("GEMINI.template.md", values)))
    elif facts["docs"]["GEMINI.md"] and "@AGENTS.md" not in (read(os.path.join(root, "GEMINI.md")) or ""):
        notes.append("GEMINI.md does not import AGENTS.md. Ask the user before changing it: keep only Gemini's "
                     "scope there and put @AGENTS.md on its first line.")
    if not facts["docs"]["CONTEXT.md"]:
        plan.append(("CONTEXT.md", template("CONTEXT.template.md", values)))
    if not facts["docs"]["docs/PRD.md"]:
        plan.append((os.path.join("docs", "PRD.md"), template("PRD.template.md", values)))
    if not facts["docs"]["docs/adr/README.md"]:
        plan.append((os.path.join("docs", "adr", "README.md"), template("adr-README.template.md", values)))
        if facts["docs"]["docs/adr"]:
            notes.append("docs/adr/ already has records: add one row per ADR to the index in docs/adr/README.md.")
    print("Stack: " + (", ".join(facts["stack"]) or "not detected"))
    for rel, text in plan:
        path = os.path.join(root, rel)
        if dry_run:
            print("would create: " + rel)
            continue
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        with open(path, "x", encoding="utf-8", newline="\n") as fh:   # "x": never overwrite
            fh.write(text)
        print("created: " + rel)
    if not plan:
        print("Nothing to create: the agent files, CONTEXT.md, docs/PRD.md and docs/adr/README.md already exist.")
    for n in notes:
        print("NOTE: " + n)
    print("Next: fill every TODO with the user (one question at a time), then run: project_docs.py check " + root)
    return 0


def slugify(title, limit=50):
    """'Login só com e-mail' -> 'login-so-com-e-mail' (ASCII, cut at a word, at most `limit` chars)."""
    plain = unicodedata.normalize("NFKD", title).encode("ascii", "ignore").decode()
    slug = ""
    for word in re.findall(r"[a-z0-9]+", plain.lower()):
        longer = slug + "-" + word if slug else word
        if len(longer) > limit and slug:
            break
        slug = longer
    return slug[:limit]


def new_adr(root, title, kind, dry_run):
    title = " ".join((title or "").split())
    slug = slugify(title)
    if not slug:
        print('error: give the decision with --title, e.g. --title "MySQL on Hostinger"', file=sys.stderr)
        return 2
    adr_dir = os.path.join(root, "docs", "adr")
    if not os.path.isdir(adr_dir):
        print("error: no docs/adr/ yet. Run first: project_docs.py init " + root, file=sys.stderr)
        return 2
    numbers = [int(m.group(1)) for m in (re.match(r"(\d{4})-", n) for n in os.listdir(adr_dir)) if m]
    if os.path.exists(os.path.join(adr_dir, "README.md")):   # folded or retired numbers are never reused
        numbers += [int(n) for n in re.findall(r"\bADR (\d{4})\b", read(os.path.join(adr_dir, "README.md")) or "")]
    number = max(numbers, default=0) + 1
    name = "%04d-%s.md" % (number, slug)
    if dry_run:
        print("would create: docs/adr/" + name)
        return 0
    text = template("adr.template.md", {"NUMBER": str(number), "TITLE": title, "TYPE": kind,
                                        "DATE": datetime.date.today().isoformat()})
    with open(os.path.join(adr_dir, name), "x", encoding="utf-8", newline="\n") as fh:   # "x": never overwrite
        fh.write(text)
    print("created: docs/adr/" + name)
    index = os.path.join(adr_dir, "README.md")
    if os.path.exists(index):
        with open(index, "a", encoding="utf-8", newline="\n") as fh:
            fh.write("| [%04d](%s) | %s |\n" % (number, name, title))
        print("indexed: docs/adr/README.md")
    print("Next: confirm it meets the bar in docs/adr/README.md, fill Context, Decision, Rejected alternatives and "
          "Consequences with the user (one question at a time), then run: project_docs.py check " + root)
    return 0


# ---------------------------------------------------------------- check

RULES = {
    "DOC-AGENTS": ("No AGENTS.md or CLAUDE.md: agents start every session without the project's rules.",
                   "Run: project_docs.py init <project>"),
    "DOC-SHARED": ("CLAUDE.md exists but AGENTS.md does not: other agents (Codex, Cursor) miss the rules.",
                   "Move the shared rules to AGENTS.md and keep @AGENTS.md at the top of CLAUDE.md."),
    "DOC-IMPORT": ("An agent file (CLAUDE.md, GEMINI.md) does not import AGENTS.md: that agent will not read it.",
                   "Put @AGENTS.md on its first line and keep only that agent's scope below it."),
    "DOC-COMMANDS": ("AGENTS.md has no commands in backticks: agents will guess how to test and build.",
                     "Add a ## Commands section with the real install, dev, test, lint and build commands."),
    "DOC-GENERIC": ("Generic advice: any project could have this line, so it only costs attention.",
                    "Delete it, or replace it with the project-specific rule and its reason."),
    "DOC-PREF": ("A preference without a reason: agents follow it blindly or ignore it.",
                 "Add why (\"because ...\"), or delete it if a linter or formatter already enforces it."),
    "DOC-TODO": ("TODO left in the docs.", "Ask the user and fill it in, or delete the line."),
    "DOC-LONG": ("Agent instructions over 300 lines: long instructions get skimmed.",
                 "Move requirements to docs/PRD.md, terms to CONTEXT.md and decisions to docs/adr/; cut what is generic."),
    "DOC-LINK": ("Relative link to a file that does not exist.", "Fix the path or remove the link."),
    "DOC-ID": ("A requirement or ADR id is cited but not defined anywhere.",
               "Fix the id, or add the BR heading to docs/PRD.md or the ADR file to docs/adr/."),
    "PRD-MISSING": ("No docs/PRD.md: requirements have no acceptance criteria and refused ideas get proposed again.",
                    "Run: project_docs.py init <project>, then fill it with the user."),
    "PRD-WHY": ("Requirement without a reason: nobody can tell if it still applies.",
                "Add **Why:** with the source - law, contract, owner decision or incident."),
    "PRD-ACCEPT": ("Requirement without acceptance criteria: nobody can prove it works.",
                   "Add **Acceptance criteria:** with observable results, including the refused case."),
    "PRD-CODE": ("Source file named in a requirement: the PRD says what, not how, and file names go stale.",
                 "Cite the BR id from the code instead; put where it is enforced in AGENTS.md 'What must never break'."),
    "CTX-RULES": ("Business rules (BR-NNN) live in CONTEXT.md: the glossary and the requirements get mixed.",
                  "Move each BR to docs/PRD.md with Rule, Why and Acceptance criteria; keep only terms in CONTEXT.md."),
    "DOC-SECRET": ("Something that looks like a secret is written in the docs (value hidden here).",
                   "Remove it, replace with the variable name (e.g. DB_PASSWORD), and rotate the secret if it was ever committed."),
    "CTX-WHY": ("Business rule without a reason: nobody can tell if it still applies.",
                "Add **Why:** with the source - law, contract, owner decision or incident."),
    "CTX-WHERE": ("Business rule without the place where it is enforced.",
                  "Add **Enforced in:** with the server file, function or database constraint."),
    "CTX-CLIENT": ("Business rule enforced only in the front-end: anyone can bypass it.",
                   "Enforce it on the server (API, controller, database constraint); the front-end may only repeat it for UX."),
    "ADR-NAME": ("File in docs/adr/ not named NNNN-short-slug.md.", "Rename it, e.g. 0002-mysql-on-hostinger.md."),
    "ADR-REJECTED": ("ADR without rejected alternatives: a reader cannot tell it was a real choice.",
                     "Add ## Rejected alternatives: why each option was tempting and what rules it out."),
    "ADR-CONSEQ": ("ADR without consequences: the cost and how it fails are unknown.",
                   "Add ## Consequences: what it costs, and whether it fails loudly or quietly, open or closed."),
    "ADR-INDEX": ("ADR missing from the index in docs/adr/README.md.", "Add a row: | [NNNN](file.md) | the decision |"),
    "ADR-NUM": ("Two ADRs share a number.", "Renumber the newer one."),
}
ACRONYMS = re.compile(r"\b(DRY|SOLID|KISS|YAGNI)\b")   # case-sensitive: "solid colour" is fine
GENERIC = re.compile(
    r"\b(clean code|c[oó]digo limpo|best practices|boas pr[aá]ticas|"
    r"(meaningful|descriptive|good|clear) (variable |function )?names|nomes (claros|descritivos|significativos)|"
    r"keep (it|the code|code|functions) (simple|small|clean)|write (good|clean|readable|maintainable) code|"
    r"comment (your|the) code|handle errors (properly|gracefully)|be consistent|seja consistente)\b", re.I)
PREFERENCE = re.compile(r"\b(prefer|prefira|preferir)\b.{1,60}?\b(over|instead of|rather than|em vez de|"
                        r"ao inv[eé]s de|no lugar de|do que)\b", re.I)
REASON = re.compile(r"\b(because|since|so that|porque|pois|para que|j[aá] que)\b|—|:\s|\(", re.I)
SECRETS = [
    re.compile(r"AKIA[0-9A-Z]{16}"),
    re.compile(r"\bsk-(?:live|test|proj|ant)?[A-Za-z0-9_-]{20,}"),
    re.compile(r"\bgh[pousr]_[A-Za-z0-9]{30,}"),
    re.compile(r"\bxox[abprs]-[A-Za-z0-9-]{10,}"),
    re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----"),
    re.compile(r"\b[a-z][a-z0-9+]*://[^\s:/@]+:(?!pass(?:word)?@|senha@|\$|<|\{|\*)[^\s@/]{3,}@", re.I),
    # key = value where the value mixes letters and digits (a real secret, not "hashed_with_bcrypt")
    re.compile(r"(?:password|passwd|senha|secret|token|api[_-]?key)\b\s*[:=]\s*['\"]?(?!\$|<|\{|\*)"
               r"(?=[^\s'\"`]*\d)(?=[^\s'\"`]*[A-Za-z])[^\s'\"`]{8,}", re.I),
]
CLIENT_SIDE = re.compile(r"\b(front-?end|client|browser|navegador|javascript|react|vue)\b|\.(tsx|jsx|vue|svelte)\b", re.I)
SERVER_SIDE = re.compile(r"\b(server|servidor|back-?end|api|controller|service|route|handler|middleware|"
                         r"database|banco|db|constraint|trigger|model)\b|\.(php|py|go|rb|java|cs|sql)\b", re.I)


def finding(rule, severity, path, line, code=""):
    message, fix = RULES[rule]
    return {"rule": rule, "severity": severity, "file": path, "line": line, "message": message,
            "fix": fix, "code": code[:160]}


def mask(line):
    for pat in SECRETS:
        line = pat.sub("[hidden]", line)
    return line.strip()


def lint_lines(rel, text, out, instructions):
    in_code = False
    for n, line in enumerate(text.splitlines(), 1):
        if line.strip().startswith("```"):
            in_code = not in_code
        if any(p.search(line) for p in SECRETS):
            out.append(finding("DOC-SECRET", "HIGH", rel, n, mask(line)))
        if "TODO" in line:
            out.append(finding("DOC-TODO", "MEDIUM", rel, n, line.strip()))
        if instructions and not in_code and not line.lstrip().startswith(("#", "<!--", ">")):
            if GENERIC.search(line) or ACRONYMS.search(line):
                out.append(finding("DOC-GENERIC", "MEDIUM", rel, n, line.strip()))
            elif PREFERENCE.search(line) and not REASON.search(line.split(PREFERENCE.search(line).group(0), 1)[-1]):
                out.append(finding("DOC-PREF", "MEDIUM", rel, n, line.strip()))


def check_context(rel, text, out):
    blocks = re.split(r"^(?=###\s+BR-)", text, flags=re.M)
    for block in blocks:
        if not block.startswith("###"):
            continue
        line = text[:text.find(block)].count("\n") + 1
        why = re.search(r"\*\*(why|por qu[eê]|motivo)\b[^*]*\*\*\s*:?\s*(.*)", block, re.I)
        where = re.search(r"\*\*(enforced in|onde|aplicad[ao] em|garantid[ao] em)\b[^*]*\*\*\s*:?\s*(.*)", block, re.I)
        head = block.splitlines()[0].strip()
        if not why or not why.group(2).strip():
            out.append(finding("CTX-WHY", "MEDIUM", rel, line, head))
        if not where or not where.group(2).strip():
            out.append(finding("CTX-WHERE", "LOW", rel, line, head))
        elif CLIENT_SIDE.search(where.group(2)) and not SERVER_SIDE.search(where.group(2)):
            out.append(finding("CTX-CLIENT", "MEDIUM", rel, line, where.group(0).strip()))


LINK = re.compile(r"\[[^\]]*\]\(([^)\s]+)\)")
BR_REF = re.compile(r"\bBR-(\d{3,})\b")
ADR_REF = re.compile(r"\bADR[ -]?(\d{4})\b")
SOURCE_FILE = re.compile(r"`[^`\n]*\.(php|py|js|mjs|ts|tsx|jsx|vue|svelte|sql|go|rb|java|cs)`", re.I)


def br_blocks(text):
    """(line, heading, body) for each '### BR-NNN' section."""
    out = []
    for m in re.finditer(r"^###\s+BR-.*$", text, re.M):
        nxt = re.compile(r"^#{1,3}\s", re.M).search(text, m.end())
        out.append((text.count("\n", 0, m.start()) + 1, m.group(0).strip(), text[m.end():nxt.start() if nxt else len(text)]))
    return out


def check_prd(rel, text, out):
    for line, head, body in br_blocks(text):
        why = re.search(r"\*\*(why|por qu[eê]|motivo)\b[^*]*\*\*\s*:?\s*(.*)", body, re.I)
        if not why or not why.group(2).strip():
            out.append(finding("PRD-WHY", "MEDIUM", rel, line, head))
        if not re.search(r"\*\*(acceptance criteria|crit[eé]rios? de aceite)\b", body, re.I):
            out.append(finding("PRD-ACCEPT", "MEDIUM", rel, line, head))
        m = SOURCE_FILE.search(body)
        if m:
            out.append(finding("PRD-CODE", "LOW", rel, line, m.group(0)))


def prose(text):
    """Lines outside fenced code blocks, with their numbers."""
    in_code = False
    for n, line in enumerate(text.splitlines(), 1):
        if line.strip().startswith("```"):
            in_code = not in_code
        elif not in_code:
            yield n, line


def check_refs(root, docs, out):
    """Broken relative links, and BR/ADR ids cited but not defined."""
    brs, adrs = set(), set()
    for rel, text in docs.items():
        if rel in ("docs/PRD.md", "CONTEXT.md"):
            brs.update(re.findall(r"^###\s+BR-(\d{3,})", text, re.M))
        m = re.fullmatch(r"docs/adr/(\d{4})-.*\.md", rel)
        if m:
            adrs.add(m.group(1))
        if rel == "docs/adr/README.md":   # folded or retired numbers stay valid references
            adrs.update(ADR_REF.findall(text) + re.findall(r"\[(\d{4})\]", text))
    for rel, text in docs.items():
        base = os.path.dirname(os.path.join(root, rel))
        for n, line in prose(text):
            for target in LINK.findall(line):
                if re.match(r"[a-z][a-z0-9+.-]*:|#|<|\{", target, re.I):
                    continue
                path = target.split("#", 1)[0]
                if path and not os.path.exists(os.path.normpath(os.path.join(base, path))):
                    out.append(finding("DOC-LINK", "MEDIUM", rel, n, target))
            # "new ids continue from BR-022" names the next free id, which does not exist yet by definition
            code_free = re.sub(r"`[^`]*`|\b(continues? from|next free|pr[oó]xim[oa])\b.*", "", line, flags=re.I)
            for num in BR_REF.findall(code_free):
                if num not in brs:
                    out.append(finding("DOC-ID", "MEDIUM", rel, n, "BR-" + num))
            for num in ADR_REF.findall(code_free):
                if num not in adrs:
                    out.append(finding("DOC-ID", "MEDIUM", rel, n, "ADR " + num))


def check(root):
    out = []
    p = lambda *parts: os.path.join(root, *parts)
    agents = read(p("AGENTS.md"))
    claude_rel = "CLAUDE.md" if os.path.exists(p("CLAUDE.md")) else os.path.join(".claude", "CLAUDE.md")
    claude = read(p(claude_rel))
    gemini = read(p("GEMINI.md"))
    if agents is None and claude is None:
        out.append(finding("DOC-AGENTS", "HIGH", "AGENTS.md", 0))
    elif agents is None:
        out.append(finding("DOC-SHARED", "MEDIUM", "AGENTS.md", 0))
    else:
        for rel, text in ((claude_rel, claude), ("GEMINI.md", gemini)):
            if (rel == claude_rel and text is None) or (text is not None and "@AGENTS.md" not in text):
                out.append(finding("DOC-IMPORT", "MEDIUM", rel, 0))
    if agents is not None and not re.search(r"`[^`\n]{2,}`", agents):
        out.append(finding("DOC-COMMANDS", "MEDIUM", "AGENTS.md", 0))
    total = sum(t.count("\n") for t in (agents, claude, gemini) if t)
    if total > 300:
        out.append(finding("DOC-LONG", "LOW", "AGENTS.md", 0, "%d lines" % total))
    docs = {}
    for rel, text in (("AGENTS.md", agents), (claude_rel.replace(os.sep, "/"), claude), ("GEMINI.md", gemini)):
        if text:
            docs[rel] = text
            lint_lines(rel, text, out, instructions=True)
    for rel in ("CONTEXT.md", "CONTEXT-MAP.md"):
        text = read(p(rel))
        if text:
            docs[rel] = text
            lint_lines(rel, text, out, instructions=False)
            if re.search(r"^###\s+BR-", text, re.M):
                out.append(finding("CTX-RULES", "LOW", rel, 0))
                check_context(rel, text, out)
    prd = read(p("docs", "PRD.md"))
    if prd is None:
        out.append(finding("PRD-MISSING", "LOW", "docs/PRD.md", 0))
    else:
        docs["docs/PRD.md"] = prd
        lint_lines("docs/PRD.md", prd, out, instructions=False)
        check_prd("docs/PRD.md", prd, out)
    adr_dir = p("docs", "adr")
    if os.path.isdir(adr_dir):
        numbers = {}
        index = read(os.path.join(adr_dir, "README.md"))
        if index is not None:
            docs["docs/adr/README.md"] = index
        for name in sorted(os.listdir(adr_dir)):
            if not name.endswith(".md") or name in ADR_EXTRA:
                continue
            rel = "docs/adr/" + name
            m = ADR_FILE.fullmatch(name)
            if not m:
                out.append(finding("ADR-NAME", "MEDIUM", rel, 0))
            else:
                numbers.setdefault(m.group(1), []).append(rel)
                if index is not None and "(%s)" % name not in index:
                    out.append(finding("ADR-INDEX", "LOW", rel, 0))
            text = read(os.path.join(adr_dir, name)) or ""
            docs[rel] = text
            lint_lines(rel, text, out, instructions=False)
            # records made with the older template (## Trade-offs) still pass
            if not re.search(r"^#{2,3}\s*(rejected alternatives|rejected options|alternativas rejeitadas|"
                             r"trade-?offs?|custos e ganhos)\b", text, re.I | re.M):
                out.append(finding("ADR-REJECTED", "MEDIUM", rel, 0))
            if not re.search(r"^#{2,3}\s*(consequences|consequ[eê]ncias)\b", text, re.I | re.M):
                out.append(finding("ADR-CONSEQ", "LOW", rel, 0))
        for rels in numbers.values():
            if len(rels) > 1:
                out.append(finding("ADR-NUM", "LOW", rels[-1], 0, ", ".join(rels)))
    check_refs(root, docs, out)
    out.sort(key=lambda f: (SEVERITIES.index(f["severity"]), f["file"], f["line"]))
    return out


def report(findings, as_json):
    count = {s: sum(1 for f in findings if f["severity"] == s) for s in SEVERITIES}
    blocked = count["HIGH"] > 0
    if as_json:
        print(json.dumps({"summary": count, "blocked": blocked, "findings": findings}, ensure_ascii=False, indent=2))
        return blocked
    print("Project docs check: %d findings (HIGH %d, MEDIUM %d, LOW %d)"
          % (len(findings), count["HIGH"], count["MEDIUM"], count["LOW"]))
    for f in findings:
        where = "%s:%d" % (f["file"], f["line"]) if f["line"] else f["file"]
        print("\n[%s] %s  %s\n  %s\n  Fix: %s" % (f["severity"], f["rule"], where, f["message"], f["fix"]))
        if f["code"]:
            print("  > " + f["code"])
    print("\nResult: " + ("BLOCKED (fix every HIGH)" if blocked else "PASS (0 high)"))
    return blocked


SAMPLE = {
    "AGENTS.md": "# AGENTS.md\n\n## Rules\n\n- Write clean code and follow best practices.\n"
                 "- Prefer arrays over lists.\n- Prefer server components over client components because "
                 "the prices must never reach the browser bundle.\n- DB: mysql://app:S3cretPass@localhost/shop\n"  # secrets-ok: fake
                 "- TODO: commands\n",
    "CLAUDE.md": "Use the skills.\n",
    "GEMINI.md": "# Gemini\n\nSee [the rules](AGENT.md).\n",
    "CONTEXT.md": "# Shop\n\nOnline shop.\n\n## Business rules\n\n### BR-001: Max discount 30%\n\n"
                  "- **Rule:** discounts never exceed 30%.\n- **Enforced in:** React checkout form\n\n"
                  "### BR-002: Refund within 7 days\n\n- **Rule:** online purchases can be returned within 7 days.\n"
                  "- **Why:** Brazilian Consumer Code, art. 49\n- **Enforced in:** api/refunds.php\n",
    "docs/PRD.md": "# PRD: Shop\n\n## Requirements\n\n### BR-003: Free shipping over R$ 200\n\n"
                   "- **Rule:** orders over R$ 200 ship free.\n- **Why:** owner decision.\n"
                   "- **Enforced in:** `app/Shipping.php`\n\nSee BR-009 and ADR 0007.\n",
    "docs/adr/0001-use-mysql.md": "# 1. Use MySQL\n\nWe use MySQL because Hostinger offers it.\n",
    "docs/adr/notes.md": "# Notes\n\nmisc\n",
}


def main():
    ap = argparse.ArgumentParser(description="Set up and check AGENTS.md, CLAUDE.md, GEMINI.md, CONTEXT.md, "
                                             "docs/PRD.md and docs/adr/.")
    ap.add_argument("command", nargs="?", choices=("scan", "init", "check", "adr"))
    ap.add_argument("path", nargs="?", default=".", help="project folder (default: current folder)")
    ap.add_argument("--dry-run", action="store_true", help="init and adr: show what would be created")
    ap.add_argument("--gemini", action="store_true", help="init: also create GEMINI.md (a second agent works here)")
    ap.add_argument("--title", help="adr: the decision in one line")
    ap.add_argument("--type", default="software", choices=("software", "business-rule", "process"),
                    help="adr: kind of decision (default: software)")
    ap.add_argument("--json", action="store_true", help="JSON output (scan and check)")
    ap.add_argument("--sample", action="store_true", help="check a built-in set of bad docs")
    args = ap.parse_args()
    if args.sample:
        with tempfile.TemporaryDirectory() as tmp:
            for rel, text in SAMPLE.items():
                os.makedirs(os.path.dirname(os.path.join(tmp, rel)), exist_ok=True)
                with open(os.path.join(tmp, rel), "w", encoding="utf-8") as fh:
                    fh.write(text)
            report(check(tmp), args.json)
        return 0
    if not args.command or not os.path.isdir(args.path):
        ap.print_usage(sys.stderr)
        print("error: give scan, init, check or adr and an existing project folder, or --sample", file=sys.stderr)
        return 2
    if args.command == "adr":
        return new_adr(args.path, args.title, args.type, args.dry_run)
    if args.command == "scan":
        facts = scan(args.path)
        if args.json:
            print(json.dumps(facts, ensure_ascii=False, indent=2))
        else:
            print("Stack: " + (", ".join(facts["stack"]) or "not detected"))
            print("Commands found:\n" + (render_commands(facts) if facts["commands"] else "  none"))
            print("Docs: " + ", ".join("%s=%s" % kv for kv in facts["docs"].items()))
        return 0
    if args.command == "init":
        return init(args.path, args.dry_run, args.gemini)
    return 1 if report(check(args.path), args.json) else 0


if __name__ == "__main__":
    sys.exit(main())
