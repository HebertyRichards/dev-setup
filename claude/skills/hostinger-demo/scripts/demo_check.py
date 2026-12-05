#!/usr/bin/env python3
"""demo_check.py - check a demo that is already online before sending the link to anyone.

Stdlib only. Opens the live address and blocks on what makes a public demo unsafe: no HTTPS,
pages that do not open, search engines allowed to index it, no "demo" banner, and internal files
(.env, .git, app code) reachable from the internet. Never prints a response body, so an exposed
.env is reported without showing its values.

Usage:
  python demo_check.py https://seagreen-owl-123456.hostingersite.com
  python demo_check.py https://<demo> --path /admin/login.php --expose /app/init.php
  python demo_check.py https://<demo> --json

Exit: 0 = PASS (no HIGH); 1 = BLOCKED (at least one HIGH); 2 = usage error.
"""
import argparse
import json
import re
import sys
import time
import uuid
import urllib.error
import urllib.parse
import urllib.request

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(errors="replace")

SEVERITIES = ("HIGH", "MEDIUM", "LOW")
TIMEOUT = 15
RETRIES = 2
MAX_BYTES = 1024 * 1024
DEFAULT_EXPOSE = ("/.env", "/.git/config", "/.git/HEAD")
# A real hit on these files has this shape; a "not found" page served with 200 does not.
SIGNATURES = {
    "/.env": re.compile(r"^\s*[A-Z][A-Z0-9_]*\s*=", re.M),
    "/.git/config": re.compile(r"^\s*\[core\]", re.M),
    "/.git/HEAD": re.compile(r"^ref: refs/|^[0-9a-f]{40}\s*$", re.M),
}
RULES = {
    "HOST-HTTPS": ("The link is not HTTPS: the browser shows 'not secure' and logins travel in clear text.",
                   "Use the https:// address; turn on SSL for the site in hPanel if it is missing."),
    "HOST-DOWN": ("A page that must open did not return 200.",
                  "Open the deploy log (hosting_get-deployment for Node.js) and the site's error log, then push a fix."),
    "DEMO-NOINDEX": ("Search engines may index the demo and list it as the business's site.",
                     'Add <meta name="robots" content="noindex, nofollow"> to every page (or the X-Robots-Tag header).'),
    "DEMO-ROBOTS": ("robots.txt does not block crawlers.",
                    "Commit a robots.txt with 'User-agent: *' and 'Disallow: /' at the web root."),
    "DEMO-BANNER": ("Nothing on the home page says this is a demo.",
                    'Keep a visible <p class="demo-banner"> at the top until the contract (client-site-demos).'),
    "EXPOSED": ("An internal file opens from the internet.",
                "PHP: commit php-hostinger-security/assets/htaccess-repo-root.txt as the root .htaccess, or move the "
                "file out of the repo. Rotate any secret that was in it."),
}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


FOLLOW = urllib.request.build_opener()
STAY = urllib.request.build_opener(NoRedirect)


def fetch(url, follow=True):
    """Return (status, headers, body). Status 0 means the server could not be reached."""
    req = urllib.request.Request(url, headers={"User-Agent": "demo-check/1.0"})
    for attempt in range(RETRIES + 1):
        try:
            with (FOLLOW if follow else STAY).open(req, timeout=TIMEOUT) as resp:
                return resp.status, resp.headers, resp.read(MAX_BYTES).decode("utf-8", "replace")
        except urllib.error.HTTPError as err:
            return err.code, err.headers, ""
        except ValueError:  # malformed path (spaces, control characters): retrying will not help
            return 0, {}, ""
        except (urllib.error.URLError, OSError):
            if attempt == RETRIES:
                return 0, {}, ""
            time.sleep(2 ** attempt)


def check(base, pages, expose):
    findings = []

    def add(rule, severity, where):
        message, fix = RULES[rule]
        findings.append({"rule": rule, "severity": severity, "url": where, "message": message, "fix": fix})

    if urllib.parse.urlsplit(base).scheme != "https":
        add("HOST-HTTPS", "HIGH", base)

    home_body = ""
    for path in pages:
        status, headers, body = fetch(base + path)
        if status != 200:
            add("HOST-DOWN", "HIGH", "%s (status %s)" % (base + path, status or "no answer"))
        if path == "/" and status == 200:
            home_body = body
            robots_meta = re.search(r"<meta[^>]+name=[\"']robots[\"'][^>]*>", body, re.I)
            header = headers.get("X-Robots-Tag", "") if headers else ""
            if "noindex" not in header.lower() and not (robots_meta and "noindex" in robots_meta.group(0).lower()):
                add("DEMO-NOINDEX", "HIGH", base + "/")
            if not re.search(r"class=[\"'][^\"']*\bdemo-banner\b", body):
                add("DEMO-BANNER", "MEDIUM", base + "/")

    status, _, body = fetch(base + "/robots.txt")
    if status != 200 or not re.search(r"^\s*Disallow:\s*/\s*$", body, re.I | re.M):
        add("DEMO-ROBOTS", "MEDIUM", base + "/robots.txt")

    # Sites that answer 200 for any path (Node.js apps, custom 404) would look exposed everywhere:
    # a path that cannot exist gives the body of that "not found" page to compare against.
    _, _, missing_body = fetch("%s/demo-check-%s" % (base, uuid.uuid4().hex), follow=False)
    for path in expose:
        status, _, body = fetch(base + path, follow=False)
        if status != 200:
            continue
        signature = SIGNATURES.get(path)
        real = signature.search(body) if signature else body.strip() not in (missing_body.strip(), home_body.strip())
        if real:
            add("EXPOSED", "HIGH", base + path)
    return findings


def report(base, findings, as_json):
    count = {s: sum(1 for f in findings if f["severity"] == s) for s in SEVERITIES}
    blocked = count["HIGH"] > 0
    if as_json:
        print(json.dumps({"url": base, "summary": count, "blocked": blocked, "findings": findings},
                         ensure_ascii=False, indent=2))
        return blocked
    print("Live demo check: %s, %d findings (HIGH %d, MEDIUM %d, LOW %d)"
          % (base, len(findings), count["HIGH"], count["MEDIUM"], count["LOW"]))
    for f in findings:
        print("\n[%s] %s  %s\n  %s\n  Fix: %s" % (f["severity"], f["rule"], f["url"], f["message"], f["fix"]))
    print("\nResult: " + ("BLOCKED (fix every HIGH before sending the link)" if blocked else "PASS (0 high)"))
    return blocked


def normal_path(path):
    return path if path.startswith("/") else "/" + path


def main():
    ap = argparse.ArgumentParser(description="Check a live demo before sending the link.")
    ap.add_argument("url", help="the demo address, e.g. https://name.hostingersite.com")
    ap.add_argument("--path", action="append", default=[], help="another page that must return 200 (repeatable)")
    ap.add_argument("--expose", action="append", default=[],
                    help="an internal file that must NOT open, e.g. /app/init.php (repeatable)")
    ap.add_argument("--json", action="store_true", help="JSON output")
    args = ap.parse_args()
    parts = urllib.parse.urlsplit(args.url)
    if parts.scheme not in ("http", "https") or not parts.netloc:
        ap.print_usage(sys.stderr)
        print("error: give the full address, starting with https://", file=sys.stderr)
        return 2
    base = "%s://%s" % (parts.scheme, parts.netloc)
    pages = ["/"] + [normal_path(p) for p in args.path]
    expose = list(DEFAULT_EXPOSE) + [normal_path(p) for p in args.expose]
    return 1 if report(base, check(base, pages, expose), args.json) else 0


if __name__ == "__main__":
    sys.exit(main())
