#!/usr/bin/env python3
"""secrets_guard.py - keep credentials out of Git and out of the output, in any project.

Stdlib + the git command. It never opens .env files or other secret files: it works with file
NAMES and asks git whether each one is ignored, tracked or was ever committed. Code files are
scanned for written-in secrets, and every line shown has its values hidden.

  python secrets_guard.py check <project> [--json]   # report; exit 1 when CRITICAL or HIGH
  python secrets_guard.py fix   <project>            # add missing .gitignore rules, write .env.example
  python secrets_guard.py check --sample             # run on a built-in leaky project

fix never runs git rm and never rewrites history: it prints the commands, because removing a
committed secret does not undo the leak - the secret must be rotated first.

Exit: 0 = PASS / done; 1 = BLOCKED; 2 = usage error.
"""
import argparse
import fnmatch
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(errors="replace")

SEVERITIES = ("CRITICAL", "HIGH", "MEDIUM", "LOW")
SKIP_DIRS = {".git", "node_modules", "vendor", "venv", ".venv", "__pycache__", ".next", ".nuxt", ".svelte-kit"}
OK_MARKER = "secrets-ok"
# allow markers of other scanners are honoured too, so a project does not need two
OK_MARKERS = (OK_MARKER, "gitleaks:allow", "pragma: allowlist secret", "handoff:allow secret")
EXAMPLE_NAMES = {".env.example", ".env.sample", ".env.template", ".env.dist"}

# file name patterns -> (kind, severity when exposed). Matched on the file name only.
SECRET_FILES = [
    ((".env", ".env.*"), "environment file"),
    (("*.pem", "*.key", "*.p12", "*.pfx", "*.jks", "*.keystore", "*.ppk"), "private key or certificate"),
    (("id_rsa", "id_dsa", "id_ecdsa", "id_ed25519"), "SSH private key"),
    (("credentials.json", "client_secret*.json", "service-account*.json", "*-credentials.json",
      "*serviceaccount*.json", "firebase-adminsdk*.json"), "cloud credentials"),
    (("wp-config.php",), "WordPress config with the database password"),
    ((".npmrc", ".pypirc", ".netrc", ".git-credentials", ".htpasswd", "auth.json", ".dockercfg"), "file that can hold tokens or passwords"),
    # schema and migration .sql files are normal to commit; dumps and backups carry real data
    (("*dump*.sql", "*backup*.sql", "*.sql.gz", "*.dump", "*.sqlite", "*.sqlite3", "*.db", "*.bak"),
     "database dump or backup (personal data)"),
]
# paths probed with git check-ignore even if they do not exist: the .gitignore must cover them in advance
BASELINE = [".env", ".env.local", ".env.production", "server.key", "cert.pem", "id_rsa", "credentials.json",
            "service-account.json", "backup.sql"]
GITIGNORE_BLOCK = """
# secrets-guard: credentials and local data never go to Git
.env
.env.*
!.env.example
*.pem
*.key
*.p12
*.pfx
*.jks
*.keystore
*.ppk
id_rsa*
id_dsa*
id_ecdsa*
id_ed25519*
!*.pub
credentials.json
client_secret*.json
service-account*.json
*-credentials.json
.git-credentials
.htpasswd
*dump*.sql
*backup*.sql
*.sql.gz
*.dump
*.sqlite
*.sqlite3
*.db
*.bak
"""
CODE_EXT = (".php", ".js", ".mjs", ".cjs", ".ts", ".tsx", ".jsx", ".vue", ".svelte", ".py", ".rb", ".go",
            ".java", ".kt", ".cs", ".json", ".yml", ".yaml", ".toml", ".ini", ".xml", ".sh", ".html", ".md",
            ".tf", ".properties", ".conf")
TOKENS = [
    ("AWS access key", re.compile(r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b")),
    ("Stripe secret key", re.compile(r"\b[sr]k_live_[0-9A-Za-z]{20,}")),
    ("OpenAI/Anthropic key", re.compile(r"\bsk-(?:ant-|proj-)?[A-Za-z0-9_-]{24,}")),
    ("GitHub token", re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})")),
    ("Slack token", re.compile(r"\bxox[abprs]-[A-Za-z0-9-]{10,}")),
    ("Google API key", re.compile(r"\bAIza[0-9A-Za-z_-]{35}\b")),
    ("private key", re.compile(r"-----BEGIN (?:RSA |EC |OPENSSH |DSA |ENCRYPTED )?PRIVATE KEY-----")),
    ("password in a connection string", re.compile(
        r"\b[a-z][a-z0-9+]*://[^\s:/@'\"]+:(?!pass(?:word)?@|senha@|\$|<|\{|\*)[^\s@/'\"]{3,}@", re.I)),
    ("password or key written in the code", re.compile(
        r"(?:password|passwd|pwd|senha|secret|api_?key|access_?token|auth_?token|private_?key)\b"
        r"['\"]?\s*(?:=>|[:=])\s*['\"](?=[^'\"\s]*\d)(?=[^'\"\s]*[A-Za-z])[^'\"\s]{8,}['\"]", re.I)),
]
READS_ENV = re.compile(r"getenv|process\.env|import\.meta\.env|os\.environ|\$_ENV|\benv\(|ENV\[|ENV\.fetch|Getenv", re.I)
ENV_NAMES = [
    re.compile(r"getenv\(\s*['\"]([A-Z][A-Z0-9_]*)['\"]"),
    re.compile(r"\$_ENV\[\s*['\"]([A-Z][A-Z0-9_]*)['\"]"),
    re.compile(r"\benv\(\s*['\"]([A-Z][A-Z0-9_]*)['\"]"),
    re.compile(r"process\.env(?:\.|\[\s*['\"])([A-Z][A-Z0-9_]*)"),
    re.compile(r"import\.meta\.env\.([A-Z][A-Z0-9_]*)"),
    re.compile(r"os\.environ(?:\.get\(\s*|\[\s*)['\"]([A-Z][A-Z0-9_]*)['\"]"),
    re.compile(r"ENV(?:\.fetch\(\s*|\[\s*)['\"]([A-Z][A-Z0-9_]*)['\"]"),
    re.compile(r"os\.Getenv\(\s*\"([A-Z][A-Z0-9_]*)\""),
]
BUILTIN_ENV = {"MODE", "DEV", "PROD", "SSR", "BASE_URL", "PATH", "HOME", "PWD", "TEMP", "TMP"}
PUBLIC_PREFIX = re.compile(r"^(NEXT_PUBLIC_|VITE_|REACT_APP_|NUXT_PUBLIC_|PUBLIC_|EXPO_PUBLIC_|GATSBY_)")
SENSITIVE_NAME = re.compile(r"SECRET|PRIVATE|PASSWORD|PASSWD|SERVICE_ROLE|DB_PASS|DATABASE_URL")

RULES = {
    "TRACKED": ("Secret file is in Git ({kind}). Everyone with the repo has it, in every clone and in the history.",
                "1) Rotate it now: new key/password at the provider, revoke the old one. "
                "2) git rm --cached \"{path}\" and commit. 3) Add it to .gitignore (fix does it). "
                "Rewriting history (git filter-repo) is optional and only after rotation."),
    "HISTORY": ("Secret file was committed in the past ({kind}); it is still in the Git history.",
                "Rotate the secret. Deleting the file later does not remove it from old commits."),
    "NOT-IGNORED": ("Secret file is not ignored ({kind}): the next 'git add .' commits it.",
                    "Run: secrets_guard.py fix <project>  (adds the rule to .gitignore)"),
    "BASELINE": ("The .gitignore does not cover '{name}' yet: a file with that name would be committed.",
                 "Run: secrets_guard.py fix <project>"),
    "EXAMPLE-IGNORED": (".env.example is ignored: the list of required variables never reaches the team.",
                        "Add !.env.example after the .env.* rule (fix does it)."),
    "EXAMPLE-VALUE": (".env.example holds what looks like a real value.",
                      "Keep only the variable names (KEY=) in .env.example and rotate the value if it was committed."),
    "HARDCODED": ("{kind} written in a file that goes to Git (value hidden).",
                  "Move it to an environment variable read on the server, rotate it, "
                  "and add '{marker}' to the line only if it is a fake value."),
    "PUBLIC-ENV": ("Variable {name} has a public prefix: its value is bundled into the JavaScript sent to every visitor.",
                   "Use it only on the server under a name without NEXT_PUBLIC_/VITE_/REACT_APP_; the browser calls your API instead."),
    "NO-GIT": ("Not a Git repository: ignore rules could not be verified with git.",
               "Run git init, then run this check again before the first commit."),
}


def finding(rule, severity, path, line=0, code="", **fmt):
    message, fix = RULES[rule]
    fmt.setdefault("path", path)
    fmt.setdefault("name", "")
    fmt.setdefault("kind", "")
    fmt.setdefault("marker", OK_MARKER)
    return {"rule": rule, "severity": severity, "file": path, "line": line,
            "message": message.format(**fmt), "fix": fix.format(**fmt), "code": code[:160]}


def hide(line):
    for _, pat in TOKENS:
        line = pat.sub("[hidden]", line)
    line = re.sub(r"""(['"])(?:\\.|(?!\1).)*\1""", r"\1***\1", line)   # every quoted string too
    return line.strip()


def git(root, *args):
    try:
        r = subprocess.run(["git", "-C", root, "-c", "core.quotepath=off"] + list(args), capture_output=True, text=True,
                           encoding="utf-8", errors="replace")
    except OSError:
        return None
    return r


def is_repo(root):
    if not shutil.which("git"):
        return False
    r = git(root, "rev-parse", "--is-inside-work-tree")
    return bool(r and r.returncode == 0 and r.stdout.strip() == "true")


def secret_kind(name):
    if name.lower() in EXAMPLE_NAMES or name.endswith(".pub") or name == "wp-config-sample.php":
        return None
    for patterns, kind in SECRET_FILES:
        if any(fnmatch.fnmatch(name.lower(), p) for p in patterns):
            return kind
    return None


def walk(root):
    for dirpath, dirs, names in os.walk(root):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for n in names:
            yield os.path.relpath(os.path.join(dirpath, n), root).replace(os.sep, "/")


def ignored_set(root, paths):
    """Paths git would ignore. NUL-separated bytes: text mode on Windows turns \\n into \\r\\n and breaks matching."""
    if not paths:
        return set()
    r = subprocess.run(["git", "-C", root, "-c", "core.quotepath=off", "check-ignore", "--no-index", "--stdin", "-z"],
                       input=("\0".join(paths) + "\0").encode("utf-8"), capture_output=True)
    return {p for p in r.stdout.decode("utf-8", "replace").split("\0") if p}


def check(root):
    out = []
    repo = is_repo(root)
    if not repo:
        out.append(finding("NO-GIT", "MEDIUM", "."))
        files = list(walk(root))
        tracked, history, ignored = set(), set(), set()
    else:
        tracked = set(git(root, "ls-files").stdout.splitlines())
        history = set(git(root, "log", "--all", "--diff-filter=A", "--name-only", "--pretty=format:").stdout.split("\n"))
        committable = set(git(root, "ls-files", "-co", "--exclude-standard").stdout.splitlines())
        files = sorted(set(walk(root)) | tracked)
        ignored = ignored_set(root, [f for f in files if f not in tracked])

    # 1. secret files, by name only
    for rel in files:
        kind = secret_kind(rel.rsplit("/", 1)[-1])
        if not kind:
            continue
        severity_down = kind.startswith("database dump")
        if rel in tracked:
            out.append(finding("TRACKED", "HIGH" if severity_down else "CRITICAL", rel, kind=kind))
        elif repo and rel not in ignored:
            out.append(finding("NOT-IGNORED", "MEDIUM" if severity_down else "HIGH", rel, kind=kind))
    for rel in sorted(h for h in history if h and h not in tracked):
        kind = secret_kind(rel.rsplit("/", 1)[-1])
        if kind:
            out.append(finding("HISTORY", "HIGH", rel, kind=kind))

    # 2. .gitignore must cover the usual names before such files exist
    if repo:
        probes = ignored_set(root, BASELINE + [".env.example"])
        for p in BASELINE:
            if p not in probes:
                out.append(finding("BASELINE", "MEDIUM", ".gitignore", name=p))
        if ".env.example" in probes:
            out.append(finding("EXAMPLE-IGNORED", "MEDIUM", ".gitignore"))

    # 3. secrets written in files that go to Git (never opens .env or secret files)
    scan = sorted(committable) if repo else files
    names = {}   # env var name -> first (file, line) where the code reads it
    for rel in scan:
        base = rel.rsplit("/", 1)[-1]
        is_example = base.lower() in EXAMPLE_NAMES
        if secret_kind(base) or not (is_example or base.lower().endswith(CODE_EXT)):
            continue
        path = os.path.join(root, rel)
        try:
            if os.path.getsize(path) > 1_000_000:
                continue
            with open(path, encoding="utf-8", errors="replace") as fh:
                lines = fh.read().splitlines()
        except OSError:
            continue
        for n, line in enumerate(lines, 1):
            if any(mark in line for mark in OK_MARKERS):
                continue
            for pat in ENV_NAMES:
                for m in pat.finditer(line):
                    names.setdefault(m.group(1), (rel, n))
            if is_example:
                m = re.match(r"\s*([A-Z][A-Z0-9_]*)\s*=\s*['\"]?([^'\"#\s]*)", line)
                if m and len(m.group(2)) >= 8 and re.search(r"\d", m.group(2)) and re.search(r"[A-Za-z]", m.group(2)) \
                        and not re.search(r"your|sua|seu|example|exemplo|change|xxx|localhost", m.group(2), re.I):
                    out.append(finding("EXAMPLE-VALUE", "HIGH", rel, n, m.group(1) + "=***"))
                continue
            for kind, pat in TOKENS:
                if pat.search(line) and not (kind.startswith("password or key") and READS_ENV.search(line)):
                    out.append(finding("HARDCODED", "HIGH", rel, n, hide(line), kind=kind))
                    break
    for name, (rel, n) in sorted(names.items()):
        if PUBLIC_PREFIX.match(name) and SENSITIVE_NAME.search(name):
            out.append(finding("PUBLIC-ENV", "HIGH", rel, n, name, name=name))
    out.sort(key=lambda f: (SEVERITIES.index(f["severity"]), f["file"], f["line"]))
    return out, sorted(n for n in names if n not in BUILTIN_ENV)


def report(findings, as_json):
    count = {s: sum(1 for f in findings if f["severity"] == s) for s in SEVERITIES}
    blocked = bool(count["CRITICAL"] or count["HIGH"])
    if as_json:
        print(json.dumps({"summary": count, "blocked": blocked, "findings": findings}, ensure_ascii=False, indent=2))
        return blocked
    print("Secrets check: %d findings (CRITICAL %d, HIGH %d, MEDIUM %d, LOW %d)"
          % (len(findings), count["CRITICAL"], count["HIGH"], count["MEDIUM"], count["LOW"]))
    for f in findings:
        where = "%s:%d" % (f["file"], f["line"]) if f["line"] else f["file"]
        print("\n[%s] %s  %s\n  %s\n  Fix: %s" % (f["severity"], f["rule"], where, f["message"], f["fix"]))
        if f["code"]:
            print("  > " + f["code"])
    print("\nResult: " + ("BLOCKED (fix every CRITICAL and HIGH before committing or publishing)"
                          if blocked else "PASS (0 critical, 0 high)"))
    return blocked


def fix(root):
    findings, names = check(root)
    gi = os.path.join(root, ".gitignore")
    try:
        with open(gi, encoding="utf-8") as fh:
            current = fh.read()
    except OSError:
        current = ""
    have = {l.strip() for l in current.splitlines()}
    missing = [l for l in GITIGNORE_BLOCK.strip().splitlines()[1:] if l.strip() not in have]
    if missing:
        with open(gi, "a", encoding="utf-8", newline="\n") as fh:
            fh.write(("" if current.endswith("\n") or not current else "\n")
                     + "\n# secrets-guard: credentials and local data never go to Git\n" + "\n".join(missing) + "\n")
        print(".gitignore: added %d rules" % len(missing))
    else:
        print(".gitignore: nothing to add")
    example = os.path.join(root, ".env.example")
    secret_names = [n for n in names if not PUBLIC_PREFIX.match(n) or not SENSITIVE_NAME.search(n)]
    if os.path.exists(example):
        with open(example, encoding="utf-8", errors="replace") as fh:
            listed = set(re.findall(r"^\s*([A-Z][A-Z0-9_]*)\s*=", fh.read(), re.M))
        extra = [n for n in secret_names if n not in listed]
        if extra:
            with open(example, "a", encoding="utf-8", newline="\n") as fh:
                fh.write("\n# added by secrets-guard: used in the code\n" + "".join(n + "=\n" for n in extra))
        print(".env.example: added %d names" % len(extra) if extra else ".env.example: already lists every name")
    elif secret_names:
        with open(example, "w", encoding="utf-8", newline="\n") as fh:
            fh.write("# Copy to .env and fill in the values. Never commit .env.\n"
                     + "".join(n + "=\n" for n in secret_names))
        print(".env.example: created with %d names (no values)" % len(secret_names))
    for f in findings:
        if f["rule"] in ("TRACKED", "HISTORY", "HARDCODED", "PUBLIC-ENV", "EXAMPLE-VALUE"):
            print("STILL TO DO BY HAND [%s] %s: %s" % (f["rule"], f["file"], f["fix"]))
    return 0


def sample():
    tmp = tempfile.mkdtemp()
    try:
        files = {
            ".env": "DB_PASSWORD=not-read-by-this-tool\n",
            "config/server.key": "not read\n",
            "public/js/app.js": "const stripe = 'sk_live_" + "a1B2c3D4e5F6g7H8i9J0k1L2m3';\n"
                                "fetch('/api', {headers: {key: process.env.NEXT_PUBLIC_SUPABASE_SERVICE_ROLE}});\n",  # secrets-ok: sample
            "src/db.php": "<?php\n$pdo = new PDO('mysql:host=localhost', 'app', getenv('DB_PASSWORD'));\n"
                          "$mail_password = 'Hunter2024secret';\n",  # secrets-ok: fake value for --sample
        }
        for rel, text in files.items():
            os.makedirs(os.path.dirname(os.path.join(tmp, rel)) or tmp, exist_ok=True)
            with open(os.path.join(tmp, rel), "w", encoding="utf-8") as fh:
                fh.write(text)
        if shutil.which("git"):
            git(tmp, "init", "-q")
            git(tmp, "add", ".env")          # staged = tracked; no commit is made
        report(check(tmp)[0], False)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    return 0


def main():
    ap = argparse.ArgumentParser(description="Keep credentials out of Git and out of the output.")
    ap.add_argument("command", nargs="?", choices=("check", "fix"))
    ap.add_argument("path", nargs="?", default=".", help="project folder (default: current folder)")
    ap.add_argument("--json", action="store_true", help="JSON output (check)")
    ap.add_argument("--sample", action="store_true", help="run check on a built-in leaky project")
    args = ap.parse_args()
    if args.sample:
        return sample()
    if not args.command or not os.path.isdir(args.path):
        ap.print_usage(sys.stderr)
        print("error: give check or fix and an existing project folder, or --sample", file=sys.stderr)
        return 2
    root = os.path.abspath(args.path)
    if args.command == "fix":
        return fix(root)
    return 1 if report(check(root)[0], args.json) else 0


if __name__ == "__main__":
    sys.exit(main())
