#!/usr/bin/env python3
"""php_security_scanner.py - flag common security bugs in a PHP project.

Stdlib only. Heuristic: it points at lines to check, it does not prove the code is safe
(authorization and business rules still need a human/agent review).

Usage:
  python php_security_scanner.py path/to/project
  python php_security_scanner.py path/to/project --json
  python php_security_scanner.py path/to/file.php
  python php_security_scanner.py --sample          # runs on a built-in vulnerable project

Exit: 0 = no CRITICAL/HIGH finding (PASS); 1 = CRITICAL or HIGH found (BLOCKED); 2 = usage error.
Reviewed false positive: end the line with   // scan-ok: reason
"""
import argparse
import json
import os
import re
import sys
import tempfile

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(errors="replace")

SEVERITIES = ("CRITICAL", "HIGH", "MEDIUM")
SKIP_DIRS = {"vendor", "node_modules", ".git"}
OK_MARKER = "scan-ok"
I = re.IGNORECASE

SUPERGLOBAL = re.compile(r"\$_(?:GET|POST|REQUEST|COOKIE|FILES)\b")
SQL = re.compile(r"\b(?:SELECT\b.*\bFROM|INSERT\s+INTO|UPDATE\s+[`\w]+\s+SET|DELETE\s+FROM)\b", I)
QUERY_CALL = re.compile(r"(?:->\s*(?:query|exec|prepare)\s*\(|\bmysqli_(?:multi_)?query\s*\()", I)
SQL_INTERPOLATED = re.compile(
    r"\"[^\"]*\b(?:SELECT|INSERT|UPDATE|DELETE)\b[^\"]*(?:\$[A-Za-z_]|\{\$)[^\"]*\"", I)
SQL_CONCAT = re.compile(r"\b(?:SELECT|INSERT|UPDATE|DELETE|WHERE|VALUES|SET)\b[^;]*['\"]\s*\.\s*\$", I)
ESCAPED = re.compile(
    r"\b(?:htmlspecialchars|htmlentities|e|intval|json_encode|number_format|urlencode|rawurlencode)\s*\(|\(int\)", I)
SHELL = re.compile(r"(?<![\w>$])(?:shell_exec|exec|system|passthru|popen|proc_open)\s*\(", I)
LOOP_START = re.compile(r"\b(?:foreach|for|while)\s*\(", I)
DO_WHILE_END = re.compile(r"\}\s*while\s*\(.*\)\s*;", I)
LOOP_END_ALT = re.compile(r"\bend(?:foreach|for|while)\b", I)
SECRET_ASSIGN = re.compile(
    r"\$\w*(?:pass|senha|secret|token|api_?key)\w*\s*=\s*(['\"])[^'\"]{3,}\1", I)
SECRET_DEFINE = re.compile(
    r"define\s*\(\s*['\"]\w*(?:PASS|SENHA|SECRET|TOKEN|KEY)\w*['\"]\s*,\s*(['\"])[^'\"]+\1", I)
PDO_LITERAL_PASS = re.compile(r"new\s+PDO\s*\([^)]*,[^,)]*,\s*(['\"])[^'\"]+\1", I)

RULES = {
    "SQL-01": ("User input ($_GET/$_POST...) inside SQL: SQL injection.",
               "Use prepare + execute: $st = $pdo->prepare('... WHERE id = ?'); $st->execute([$id]);"),
    "SQL-02": ("Variable built into the SQL text.",
               "Replace the variable with ? (or :name) and pass the value to execute()."),
    "XSS-01": ("User input printed without escaping: XSS.",
               "Escape output: <?= e($_GET['x'] ?? '') ?>  (e() = htmlspecialchars with ENT_QUOTES)."),
    "XSS-02": ("Variable printed with <?= and no escaping: check it.",
               "If the value comes from a user or the database, print it with <?= e($value) ?>."),
    "CSRF-01": ("POST form without a CSRF token.",
                "Add <input type=\"hidden\" name=\"csrf\" value=\"<?= e(csrf_token()) ?>\"> and call csrf_check()."),
    "PASS-01": ("Password hashed with md5/sha1: cracked in seconds.",
                "Use password_hash() on sign-up and password_verify() on login."),
    "RCE-01": ("eval/create_function: code execution.",
               "Remove it: there is no safe use with user input."),
    "RCE-02": ("System command built with a variable.",
               "Avoid shell commands; if unavoidable, escapeshellarg() every argument."),
    "RCE-03": ("unserialize on external data (object injection).",
               "Use json_decode instead."),
    "LFI-01": ("include/require with a path from the user.",
               "Map allowed pages in a fixed array/match; never include a user-given name."),
    "REDIR-01": ("Redirect to a URL from the user (open redirect).",
                 "Redirect only to internal paths or to a fixed allow-list."),
    "ERR-01": ("display_errors enabled: shows internals to every visitor.",
               "Production: display_errors = 0, log_errors = 1."),
    "SECRET-01": ("Password or key written in the code.",
                  "Read it from a .env/config file outside public_html (parse_ini_file)."),
    "UPLOAD-01": ("Upload without checking the real file type.",
                  "Check the type with finfo, cap the size and generate the file name."),
    "N1-01": ("Query inside a loop (N+1).",
              "Fetch everything at once with a JOIN or WHERE id IN (...)."),
    "N1-02": ("execute() inside a loop.",
              "Reads: use IN (...). Writes: wrap the loop in a transaction."),
    "HTTP-01": ("External call without a timeout.",
                "Set CURLOPT_CONNECTTIMEOUT and CURLOPT_TIMEOUT (or a stream context timeout)."),
    "SESS-01": ("Session cookie without HttpOnly/Secure/SameSite.",
                "Call session_set_cookie_params([... 'secure', 'httponly', 'samesite' ...]) before session_start()."),
    "SESS-02": ("Login without session_regenerate_id.",
                "After a successful login call session_regenerate_id(true)."),
    "RL-01": ("Login without an attempt limit.",
              "Throttle failed logins (attempts table in the database)."),
    "ENV-01": (".env inside the public folder and not blocked in .htaccess.",
               "Move .env above public_html, or block it with <FilesMatch> in .htaccess."),
}


def finding(rule, severity, path, line, code=""):
    message, fix = RULES[rule]
    return {"rule": rule, "severity": severity, "file": path, "line": line,
            "message": message, "fix": fix, "code": code.strip()[:160]}


def hide_strings(line):
    """Replace the content of every quoted string with *** (used for lines that hold a secret)."""
    return re.sub(r"""(['"])(?:\\.|(?!\1).)*\1""", r"\1***\1", line)


def is_comment(line):
    return line.strip().startswith(("//", "#", "*", "/*"))


def strip_comment(line):
    """Cut a trailing // or # comment that is outside quotes (keeps URLs and #[attributes])."""
    quote = None
    i = 0
    while i < len(line):
        ch = line[i]
        if quote:
            if ch == "\\":
                i += 1
            elif ch == quote:
                quote = None
        elif ch in "'\"":
            quote = ch
        elif line.startswith("//", i) or (ch == "#" and not line.startswith("#[", i)):
            return line[:i]
        i += 1
    return line


def scan_lines(rel, lines):
    out = []
    loops = []          # open loops: ("brace", depth) or ("alt", None) for foreach (): ... endforeach;
    depth = 0
    pending_loop = False
    for n, line in enumerate(lines, 1):
        if OK_MARKER in line or is_comment(line):
            depth += line.count("{") - line.count("}")
            continue

        original = line
        line = strip_comment(line)
        secret = (not re.search(r"getenv|\$_ENV|\$_SERVER|parse_ini_file|\$config", line, I)
                  and bool(SECRET_ASSIGN.search(line) or SECRET_DEFINE.search(line) or PDO_LITERAL_PASS.search(line)))

        def add(rule, sev):
            # a line holding a secret is shown with every string hidden, so the value never reaches the output
            out.append(finding(rule, sev, rel, n, hide_strings(original) if secret else original))

        has_sg = bool(SUPERGLOBAL.search(line))

        if (SQL.search(line) or QUERY_CALL.search(line)) and has_sg:
            add("SQL-01", "CRITICAL")
        elif SQL_INTERPOLATED.search(line) or (SQL.search(line) and SQL_CONCAT.search(line)):
            add("SQL-02", "HIGH")

        prints = re.search(r"\b(?:echo|print)\b|<\?=", line, I)
        if prints and has_sg and not ESCAPED.search(line):
            add("XSS-01", "HIGH")
        elif re.search(r"<\?=\s*\$", line) and not ESCAPED.search(line):
            add("XSS-02", "MEDIUM")

        if re.search(r"\b(?:md5|sha1)\s*\(", line, I) and re.search(r"senha|password|pass\b|pwd", line, I):
            add("PASS-01", "HIGH")

        if re.search(r"(?<![\w>$])(?:eval|create_function)\s*\(", line, I):
            add("RCE-01", "CRITICAL")
        shell = SHELL.search(line)
        if shell:
            args = line[shell.end():]
            if has_sg:
                add("RCE-02", "CRITICAL")
            elif "$" in args and "escapeshellarg" not in line:
                add("RCE-02", "HIGH")
        if re.search(r"\bunserialize\s*\(", line, I):
            if has_sg:
                add("RCE-03", "CRITICAL")
            elif re.search(r"unserialize\s*\(\s*\$", line, I):
                add("RCE-03", "HIGH")
        if re.search(r"\b(?:include|require)(?:_once)?\b", line, I) and has_sg:
            add("LFI-01", "CRITICAL")
        if re.search(r"header\s*\(\s*['\"]Location:", line, I) and has_sg:
            add("REDIR-01", "MEDIUM")
        if re.search(r"ini_set\s*\(\s*['\"]display_errors['\"]\s*,\s*['\"]?(?:1|on|true)['\"]?\s*\)", line, I):
            add("ERR-01", "MEDIUM")

        if secret:
            add("SECRET-01", "HIGH")

        if loops and QUERY_CALL.search(line):
            add("N1-01", "HIGH")
        elif loops and re.search(r"->\s*execute\s*\(", line):
            add("N1-02", "MEDIUM")

        # Track loop scope: braces, brace on the next line, and the alt syntax
        starts = None if DO_WHILE_END.search(line) else LOOP_START.search(line)
        if pending_loop and line.strip().startswith("{"):
            loops.append(("brace", depth))
        pending_loop = False
        if starts:
            if re.search(r"\)\s*:\s*(?:\?>)?\s*$", line):
                loops.append(("alt", None))
            elif "{" in line[starts.start():]:
                loops.append(("brace", depth))
            elif not line.rstrip().endswith(";"):
                pending_loop = True
        depth += line.count("{") - line.count("}")
        while loops and loops[-1][0] == "brace" and depth <= loops[-1][1]:
            loops.pop()
        if LOOP_END_ALT.search(line) and loops and loops[-1][0] == "alt":
            loops.pop()
    return out


def first_line(lines, pattern):
    for n, line in enumerate(lines, 1):
        if re.search(pattern, line, I) and OK_MARKER not in line:
            return n, line
    return None, ""


def scan_file_level(rel, text, lines):
    out = []
    n, line = first_line(lines, r"<form[^>]*method\s*=\s*['\"]?post")
    if n and not re.search(r"csrf", text, I):
        out.append(finding("CSRF-01", "HIGH", rel, n, line))
    n, line = first_line(lines, r"\bmove_uploaded_file\s*\(")
    if n and not re.search(r"finfo|mime_content_type|getimagesize|exif_imagetype", text, I):
        out.append(finding("UPLOAD-01", "HIGH", rel, n, line))
    n, line = first_line(lines, r"\bcurl_init\s*\(")
    if n and "CURLOPT_TIMEOUT" not in text:
        out.append(finding("HTTP-01", "MEDIUM", rel, n, line))
    n, line = first_line(lines, r"file_get_contents\s*\(\s*['\"]https?://")
    if n and not re.search(r"['\"]timeout['\"]", text):
        out.append(finding("HTTP-01", "MEDIUM", rel, n, line))
    n, line = first_line(lines, r"\bpassword_verify\s*\(")
    if n and "session_regenerate_id" not in text:
        out.append(finding("SESS-02", "MEDIUM", rel, n, line))
    return out


def env_exposed(root, env_path):
    """Is this .env in a web-served folder with no .htaccess rule blocking it?"""
    d = os.path.dirname(env_path)
    parts = os.path.relpath(d, root).replace("\\", "/").split("/")
    if "public_html" not in parts and not os.path.exists(os.path.join(d, "index.php")):
        return False
    cur = d
    while True:
        ht = os.path.join(cur, ".htaccess")
        if os.path.isfile(ht):
            with open(ht, encoding="utf-8", errors="replace") as fh:
                if re.search(r"\benv\b", fh.read(), I):
                    return False
        if os.path.abspath(cur) == os.path.abspath(root):
            return True
        cur = os.path.dirname(cur)


def scan(root):
    findings, texts, files = [], {}, 0
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for name in filenames:
            path = os.path.join(dirpath, name)
            rel = os.path.relpath(path, root).replace("\\", "/")
            if name == ".env" and env_exposed(root, path):
                findings.append(finding("ENV-01", "HIGH", rel, 1))
            if not name.lower().endswith((".php", ".phtml", ".inc")):
                continue
            files += 1
            with open(path, encoding="utf-8", errors="replace") as fh:
                text = fh.read()
            lines = text.splitlines()
            texts[rel] = (text, lines)
            findings += scan_lines(rel, lines)
            findings += scan_file_level(rel, text, lines)

    # Project-wide rules
    alltext = "\n".join(t for t, _ in texts.values())
    for rel, (_, lines) in sorted(texts.items()):
        n, line = first_line(lines, r"\bsession_start\s*\(")
        if n and not re.search(r"session_set_cookie_params|cookie_httponly", alltext, I):
            findings.append(finding("SESS-01", "MEDIUM", rel, n, line))
            break
    for rel, (_, lines) in sorted(texts.items()):
        n, line = first_line(lines, r"\bpassword_verify\s*\(")
        if n and not re.search(r"attempt|tentativa|rate.?limit|throttl|lockout", alltext, I):
            findings.append(finding("RL-01", "MEDIUM", rel, n, line))
            break
    findings.sort(key=lambda f: (SEVERITIES.index(f["severity"]), f["file"], f["line"]))
    return files, findings


def report(files, findings, as_json):
    count = {s: sum(1 for f in findings if f["severity"] == s) for s in SEVERITIES}
    blocked = count["CRITICAL"] + count["HIGH"] > 0
    if as_json:
        print(json.dumps({"files_scanned": files, "summary": count, "blocked": blocked,
                          "findings": findings}, ensure_ascii=False, indent=2))
        return blocked
    print("PHP security scan: %d files, %d findings (CRITICAL %d, HIGH %d, MEDIUM %d)"
          % (files, len(findings), count["CRITICAL"], count["HIGH"], count["MEDIUM"]))
    for f in findings:
        print("\n[%s] %s  %s:%d\n  %s\n  Fix: %s" % (
            f["severity"], f["rule"], f["file"], f["line"], f["message"], f["fix"]))
        if f["code"]:
            print("  > " + f["code"])
    print("\nResult: " + ("BLOCKED (fix every CRITICAL and HIGH before publishing)" if blocked
                          else "PASS (0 critical, 0 high)"))
    if count["MEDIUM"]:
        print("MEDIUM findings do not block, but review each one.")
    return blocked


SAMPLE = {
    "public_html/login.php": """<?php
session_start();
$pdo = new PDO('mysql:host=localhost;dbname=app', 'app', 'secret123');
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $user = $pdo->query("SELECT * FROM users WHERE email = '" . $_POST['email'] . "'")->fetch();
    if ($user && md5($_POST['password']) === $user['password']) {
        $_SESSION['id'] = $user['id'];
    }
}
?>
<form method="post"><input name="email"><input name="password" type="password"></form>
<p>Hello, <?= $_GET['name'] ?></p>
""",
    "public_html/orders.php": """<?php
$orders = $pdo->query('SELECT id, customer_id FROM orders')->fetchAll();
foreach ($orders as $o) {
    $st = $pdo->prepare('SELECT name FROM customers WHERE id = ?');
    $st->execute([$o['customer_id']]);
}
$ch = curl_init('https://api.example.com/shipping');
""",
    "public_html/.env": "DB_PASS=secret\n",
}


def main():
    ap = argparse.ArgumentParser(description="Flag common security bugs in a PHP project.")
    ap.add_argument("path", nargs="?", help="project folder or a single .php file")
    ap.add_argument("--json", action="store_true", help="JSON output")
    ap.add_argument("--sample", action="store_true", help="scan a built-in vulnerable project")
    args = ap.parse_args()
    if args.sample:
        with tempfile.TemporaryDirectory() as tmp:
            for rel, content in SAMPLE.items():
                path = os.path.join(tmp, rel)
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w", encoding="utf-8") as fh:
                    fh.write(content)
            report(*scan(tmp), args.json)
        return 0
    if not args.path:
        ap.print_usage(sys.stderr)
        print("error: give a project folder, a .php file, or --sample", file=sys.stderr)
        return 2
    if not os.path.exists(args.path):
        print("error: path not found: " + args.path, file=sys.stderr)
        return 2
    if os.path.isfile(args.path):
        with open(args.path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        lines = text.splitlines()
        name = os.path.basename(args.path)
        found = scan_lines(name, lines) + scan_file_level(name, text, lines)
        found.sort(key=lambda f: (SEVERITIES.index(f["severity"]), f["line"]))
        return 1 if report(1, found, args.json) else 0
    return 1 if report(*scan(args.path), args.json) else 0


if __name__ == "__main__":
    sys.exit(main())
