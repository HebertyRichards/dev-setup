#!/usr/bin/env python3
"""php_security_scanner.py - flag common security bugs in a PHP project.

Stdlib only. Heuristic: it points at lines to check, it does not prove the code is safe
(authorization and business rules still need a human/agent review). AUTHZ-01, MASS-02,
TAMPER-01, FAIL-01 and SSRF-02 are hints: read the line and decide.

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
URL_INPUT = re.compile(r"\$_(?:GET|POST|REQUEST|COOKIE)\b")          # $_FILES excluded: local temp files
SG_KEY = re.compile(r"\$_(?:GET|POST|REQUEST|COOKIE)\s*\[\s*['\"](\w+)['\"]")
WHERE_ID = re.compile(r"\bWHERE\s+(?:[`\w]+\.)?`?id`?\s*=\s*(?:\?|:\w+)", I)
OWNER_COL = re.compile(r"user_?id|owner|tenant|account_?id|customer_?id|author_?id|created_by|empresa", I)
TENANT_KEY = re.compile(r"^(?:tenant|empresa|company|account|org|organization)_?id$", I)
TAMPER_KEY = re.compile(
    r"^(?:price|preco|valor|total|amount|discount|desconto|role|is_?admin|status|user_?id|owner_?id)(?:_\w+)?$", I)
MASS_ALL = re.compile(
    r"(?:->|::)\s*(?:execute|create|fill|forceFill|update|insert|save)\s*\(\s*"
    r"(?:\$_(?:POST|GET|REQUEST)\s*\)|\$request\s*->\s*(?:all|input|post)\s*\(\s*\)\s*\))", I)
FETCH_CALL = re.compile(
    r"(?<![\w>$])(?:curl_init|file_get_contents|fopen|get_headers|readfile|copy|simplexml_load_file|getimagesize)\s*\(", I)
TOKEN_VAR = re.compile(r"\$(\w*(?:token|reset|nonce|code|codigo|otp)\w*)\s*=(?!=)", I)
PREDICTABLE = re.compile(r"\b(?:uniqid|mt_rand|rand|lcg_value|microtime|time)\s*\(", I)
HOST_HEADER = re.compile(r"\$_SERVER\s*\[\s*['\"]HTTP_(?:X_FORWARDED_)?HOST['\"]\s*\]")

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
                 "Use safe_redirect() from the recipes (internal paths only) or a fixed allow-list of domains."),
    "AUTHZ-01": ("Record found by an id from the request with no owner or tenant filter (IDOR/BOLA): "
                 "check that this user may access it.",
                 "Add AND user_id = ? (and AND tenant_id = ?) with values from the session; answer 404 when "
                 "nothing comes back. Public or admin-only data: end the line with // scan-ok: reason."),
    "AUTHZ-02": ("Tenant/company id taken from the request (cross-tenant access).",
                 "Use the tenant id saved in the session at login (tenant_id() in the recipes)."),
    "MASS-01": ("The whole request array is saved (mass assignment): an attacker can add fields such as role or price.",
                "Keep only allowed fields: $data = array_intersect_key($_POST, $allowed) + $allowed; bind each one."),
    "MASS-02": ("Loop over every submitted field: check it cannot write fields the form does not have (mass assignment).",
                "Loop over a fixed list of allowed field names instead of over the request."),
    "TAMPER-01": ("Price, total, discount, role, status or owner read from the request (parameter tampering): check it.",
                  "Load prices from the database and set totals, roles, status and owner on the server."),
    "FAIL-01": ("An error returns true: if this decides access, an exception lets the request through (fail open).",
                "In security checks, log the error and return false (deny)."),
    "SSRF-01": ("The server fetches a URL or path that comes from the user (SSRF / open proxy).",
                "Use safe_fetch() from the recipes: HTTPS only, allow-listed host, public IP, no redirects."),
    "SSRF-02": ("A URL variable is fetched in a file that reads a URL from the request: check it is not user-controlled.",
                "Use safe_fetch() from the recipes: HTTPS only, allow-listed host, public IP, no redirects."),
    "RAND-01": ("Token or code made with a predictable function (uniqid/rand/time): it can be guessed (account takeover).",
                "Use bin2hex(random_bytes(32)) for tokens and random_int() for numeric codes."),
    "HOST-01": ("Link or redirect built from the Host header: an attacker can point it to their site "
                "(password-reset poisoning, cache poisoning).",
                "Build absolute links from APP_URL in .env."),
    "CORS-01": ("CORS sends back the request Origin: any site can read this API with the user's cookies.",
                "Compare HTTP_ORIGIN with a fixed list before sending it back, and add Vary: Origin."),
    "CORS-02": ("CORS open to every site (*).",
                "Fine only for public data without cookies; otherwise send a fixed list of origins."),
    "LEAK-01": ("SELECT * sent as JSON: every column (password hash, tokens, other fields) reaches the browser.",
                "List only the columns the page needs in the SELECT."),
    "HDR-01": ("No Content-Security-Policy or anti-framing header found (clickjacking, bigger XSS impact).",
               "Copy assets/htaccess.txt to public_html/.htaccess, or send the headers from bootstrap.php."),
    "CACHE-01": ("Pages show logged-in data but nothing sends Cache-Control: no-store "
                 "(a cache can serve one user's page to others).",
                 "In bootstrap.php: if (isset($_SESSION['user_id'])) header('Cache-Control: private, no-store');"),
    "DEP-01": ("composer.json without composer.lock: each install can pull different, unaudited versions (supply chain).",
               "Run composer update once, commit composer.lock, and run composer audit before publishing."),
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
            # the whole destination comes from the user = open redirect; a value after a fixed path = check it
            whole = re.search(r"Location:\s*(?:['\"]\s*\.\s*|\{?)\$_(?:GET|POST|REQUEST|COOKIE)", line, I)
            add("REDIR-01", "HIGH" if whole else "MEDIUM")
        if re.search(r"ini_set\s*\(\s*['\"]display_errors['\"]\s*,\s*['\"]?(?:1|on|true)['\"]?\s*\)", line, I):
            add("ERR-01", "MEDIUM")

        # Authorization: a record looked up by an id from the request, with no owner/tenant column
        if WHERE_ID.search(line) and not OWNER_COL.search(line):
            if URL_INPUT.search(" ".join(lines[n - 1:n + 3])):   # this line and the next three
                add("AUTHZ-01", "MEDIUM")
        keys = SG_KEY.findall(line)
        if any(TENANT_KEY.match(k) for k in keys):
            add("AUTHZ-02", "HIGH")
        elif any(TAMPER_KEY.match(k) for k in keys):
            add("TAMPER-01", "MEDIUM")

        # Mass assignment
        if MASS_ALL.search(line):
            add("MASS-01", "HIGH")
        elif re.search(r"\bforeach\s*\(\s*\$_(?:POST|GET|REQUEST)\s+as\s+\$\w+\s*=>", line, I):
            add("MASS-02", "MEDIUM")

        # Fail open: a catch that answers "yes"
        if re.search(r"\bcatch\s*\(", line, I):
            nxt = lines[n] if n < len(lines) else ""
            if re.search(r"\breturn\s+true\s*;", line, I) or re.match(r"\s*return\s+true\s*;", nxt, I):
                add("FAIL-01", "MEDIUM")

        # SSRF / open proxy: the server fetches something named by the user
        if (FETCH_CALL.search(line) or "CURLOPT_URL" in line) and URL_INPUT.search(line):
            add("SSRF-01", "HIGH")

        # Predictable tokens (password reset, e-mail confirmation, OTP)
        tok = TOKEN_VAR.search(line)
        if tok and not re.search(r"expir|_at$|ttl|time|date|len", tok.group(1), I) \
                and PREDICTABLE.search(line[tok.end():]):
            add("RAND-01", "HIGH")

        # Absolute links from the Host header (reset-link and cache poisoning)
        if HOST_HEADER.search(line) and re.search(r"https?:|//|Location|href|src=|mail|url|link", line, I):
            add("HOST-01", "MEDIUM")

        # CORS
        if re.search(r"Access-Control-Allow-Origin", line, I):
            if "HTTP_ORIGIN" in line:
                add("CORS-01", "HIGH")
            elif re.search(r"Access-Control-Allow-Origin\s*:\s*\*", line, I):
                add("CORS-02", "MEDIUM")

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
    # a URL read from the request in one line and fetched from a variable in another
    n, line = first_line(lines, r"(?<![\w>$])(?:curl_init|file_get_contents|get_headers)\s*\(\s*\$(?!_)")
    if n and "safe_fetch" not in text and re.search(
            r"\$_(?:GET|POST|REQUEST)\s*\[\s*['\"]\w*(?:url|uri|link|callback|webhook|endpoint|feed|src|image|avatar|site)\w*['\"]",
            text, I):
        out.append(finding("SSRF-02", "MEDIUM", rel, n, line))
    n, line = first_line(lines, r"\bSELECT\s+\*\s+FROM\b")
    if n and re.search(r"\bjson_encode\s*\(", text, I):
        out.append(finding("LEAK-01", "MEDIUM", rel, n, line))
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
    findings, texts, files, htaccess = [], {}, 0, []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
        for name in filenames:
            path = os.path.join(dirpath, name)
            rel = os.path.relpath(path, root).replace("\\", "/")
            if name == ".env" and env_exposed(root, path):
                findings.append(finding("ENV-01", "HIGH", rel, 1))
            if name == ".htaccess":
                with open(path, encoding="utf-8", errors="replace") as fh:
                    htaccess.append(fh.read())
            if name == "composer.json" and not os.path.exists(os.path.join(dirpath, "composer.lock")):
                findings.append(finding("DEP-01", "MEDIUM", rel, 1))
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
    if texts:
        headers = alltext + "\n" + "\n".join(htaccess)
        if not (re.search(r"content-security-policy", headers, I)
                and re.search(r"x-frame-options|frame-ancestors", headers, I)):
            findings.append(finding("HDR-01", "MEDIUM", sorted(texts)[0], 1))
        if not re.search(r"no-store", headers, I):
            for rel, (_, lines) in sorted(texts.items()):
                n, line = first_line(lines, r"\$_SESSION\s*\[\s*['\"]user_id['\"]\s*\]")
                if n:
                    findings.append(finding("CACHE-01", "MEDIUM", rel, n, line))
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
    "public_html/order.php": """<?php
if (empty($_SESSION['user_id'])) { exit; }
$st = $pdo->prepare('SELECT * FROM orders WHERE id = ?');
$st->execute([$_GET['id']]);
echo json_encode($st->fetch());
$up = $pdo->prepare('UPDATE users SET name = :name, role = :role WHERE id = :id');
$up->execute($_POST);
$preview = file_get_contents($_GET['url']);
header('Location: ' . $_GET['next']);
""",
    "public_html/.env": "DB_PASS=secret\n",
    "composer.json": "{\"require\": {\"guzzlehttp/guzzle\": \"^7.0\"}}\n",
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
