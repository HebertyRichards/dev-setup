#!/usr/bin/env python3
"""demo_validator.py - check a client site demo before showing it to the client.

Stdlib only. Looks at every .html file in a demo folder (or one file) and blocks on what makes a
demo unsafe or dishonest to show: indexable by search engines, no "demo" banner, leftover TODO or
{{placeholders}}, lorem ipsum, no way to contact the business, example reviews passed off as real,
images without alt text, no viewport.

Usage:
  python demo_validator.py demos/barbearia-navalha-de-ouro
  python demo_validator.py demos/barbearia-navalha-de-ouro/index.html --json
  python demo_validator.py --sample

Exit: 0 = PASS (no HIGH); 1 = BLOCKED (at least one HIGH); 2 = usage error.
"""
import argparse
import json
import os
import re
import sys
import tempfile
from html.parser import HTMLParser

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(errors="replace")

SEVERITIES = ("HIGH", "MEDIUM", "LOW")
MAX_BYTES = 3 * 1024 * 1024
RULES = {
    "DEMO-NOINDEX": ("Search engines may index the demo and show it as the business's site.",
                     'Add <meta name="robots" content="noindex, nofollow"> to the <head>.'),
    "DEMO-BANNER": ("Nothing tells the visitor this is a demo, not the official site.",
                    'Keep the <p class="demo-banner"> at the top of the page.'),
    "DEMO-TODO": ("Unfinished content left in the page.",
                  "Replace every TODO and {{PLACEHOLDER}} with real content, or delete that section."),
    "DEMO-LOREM": ("Lorem ipsum filler text.", "Write real, specific copy from the intake."),
    "DEMO-CTA": ("No way to contact the business (WhatsApp, phone, e-mail or booking link).",
                 "Add the main action as a link: https://wa.me/<digits>, tel:+<digits>, mailto: or the booking URL."),
    "DEMO-REVIEW": ("A review without the 'example' tag and not marked as real.",
                    "Copy a real public review and add data-real to the element (with the source), "
                    "or keep the example tag. Never present an invented review as real."),
    "DEMO-ALT": ("Image without alt text.", 'Add alt="what the photo shows" (alt="" only for decoration).'),
    "DEMO-VIEWPORT": ("No viewport meta: the page will render as a shrunken desktop on phones.",
                      '<meta name="viewport" content="width=device-width, initial-scale=1">'),
    "DEMO-WA": ("WhatsApp link with a malformed number.",
                "Use https://wa.me/ followed only by digits: country code + area code + number."),
    "DEMO-TRACK": ("Analytics or ad tracker in a demo: collects visitor data the client never agreed to.",
                   "Remove the tracking script. Add analytics only to the client's real site, with consent."),
    "DEMO-SIZE": ("Demo folder over 3 MB: slow on mobile data.", "Compress photos (WebP, ~200 KB each at most)."),
    "DEMO-HOTLINK": ("Image loaded from another site: may break, and its licence is unknown.",
                     "Use photos the client sent or licensed ones, saved in the demo folder."),
    "DEMO-ROBOTS": ("No robots.txt blocking crawlers in the demo folder.", "Add robots.txt with:\nUser-agent: *\nDisallow: /"),
}
TRACKERS = re.compile(r"googletagmanager\.com|google-analytics\.com|gtag\(|fbq\(|connect\.facebook\.net|"
                      r"static\.hotjar\.com|clarity\.ms|tiktok\.com/i18n/pixel", re.I)
CONTACT = re.compile(r"^(https://wa\.me/|https://api\.whatsapp\.com/|tel:|mailto:)", re.I)


def finding(rule, severity, path, line, code=""):
    message, fix = RULES[rule]
    return {"rule": rule, "severity": severity, "file": path, "line": line, "message": message,
            "fix": fix, "code": code[:160]}


class Page(HTMLParser):
    """Collects what the checks need: metas, links, images, banner and testimonial blocks."""

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.metas, self.links, self.images = [], [], []
        self.banner = False
        self.reviews = []          # [line, is_real, text]
        self._review = None        # [tag, depth, record]

    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        line = self.getpos()[0]
        classes = a.get("class", "").split()
        if tag == "meta":
            self.metas.append(a)
        elif tag == "a" and "href" in a:
            self.links.append((line, a["href"].strip(), classes))
        elif tag == "img":
            self.images.append((line, a))
        if "demo-banner" in classes:
            self.banner = True
        if self._review:
            if tag == self._review[0]:
                self._review[1] += 1
        elif "testimonial" in classes:
            record = [line, "data-real" in a, ""]
            self.reviews.append(record)
            self._review = [tag, 1, record]

    def handle_endtag(self, tag):
        if self._review and tag == self._review[0]:
            self._review[1] -= 1
            if self._review[1] == 0:
                self._review = None

    def handle_data(self, data):
        if self._review:
            self._review[2][2] += data


def check_html(rel, text, out, stats):
    page = Page()
    try:
        page.feed(text)
        page.close()
    except Exception as exc:  # malformed HTML should not crash the run
        stats["warnings"].append("%s: could not parse fully (%s)" % (rel, exc))
    lines = text.splitlines()

    def add(rule, sev, line, code=None):
        out.append(finding(rule, sev, rel, line, lines[line - 1].strip() if code is None and 0 < line <= len(lines) else code or ""))

    robots = [m for m in page.metas if m.get("name", "").lower() == "robots"]
    if not any("noindex" in m.get("content", "").lower() for m in robots):
        add("DEMO-NOINDEX", "HIGH", 1, "")
    if not page.banner:
        add("DEMO-BANNER", "HIGH", 1, "")
    if not any(m.get("name", "").lower() == "viewport" for m in page.metas):
        add("DEMO-VIEWPORT", "HIGH", 1, "")
    for n, line in enumerate(lines, 1):
        if "TODO" in line or re.search(r"\{\{\s*\w+\s*\}\}", line):
            add("DEMO-TODO", "HIGH", n)
        if re.search(r"lorem\s+ipsum", line, re.I):
            add("DEMO-LOREM", "HIGH", n)
        if TRACKERS.search(line):
            add("DEMO-TRACK", "MEDIUM", n)
    contact = [l for l in page.links if CONTACT.match(l[1])]
    booking = [l for l in page.links if "btn" in " ".join(l[2]) and l[1].startswith("https://")]
    if not contact and not booking:
        add("DEMO-CTA", "HIGH", 1, "")
    for line, href, _ in page.links:
        m = re.match(r"https://(?:wa\.me/|api\.whatsapp\.com/send\?phone=)([^?&#/]*)", href, re.I)
        if m and not re.fullmatch(r"\d{10,15}", m.group(1)):
            add("DEMO-WA", "MEDIUM", line, href)
    for line, is_real, body in page.reviews:
        if not is_real and not re.search(r"\b(exemplo|example)\b", body, re.I):
            add("DEMO-REVIEW", "HIGH", line)
    for line, attrs in page.images:
        if "alt" not in attrs:
            add("DEMO-ALT", "HIGH", line)
        if re.match(r"(https?:)?//", attrs.get("src", "")):
            add("DEMO-HOTLINK", "LOW", line)


def check(target):
    out, stats = [], {"files": 0, "warnings": []}
    if os.path.isfile(target):
        folder, files = os.path.dirname(os.path.abspath(target)), [os.path.abspath(target)]
    else:
        folder, files = os.path.abspath(target), []
        for dirpath, dirs, names in os.walk(folder):
            dirs[:] = [d for d in dirs if d not in ("node_modules", ".git", "vendor")]
            files += [os.path.join(dirpath, n) for n in names if n.lower().endswith((".html", ".htm"))]
    for path in sorted(files):
        rel = os.path.relpath(path, folder)
        with open(path, encoding="utf-8", errors="replace") as fh:
            check_html(rel, fh.read(), out, stats)
        stats["files"] += 1
    size = sum(os.path.getsize(os.path.join(d, n)) for d, _, ns in os.walk(folder) for n in ns)
    if size > MAX_BYTES:
        out.append(finding("DEMO-SIZE", "MEDIUM", ".", 0, "%.1f MB" % (size / 1048576)))
    robots = os.path.join(folder, "robots.txt")
    try:
        with open(robots, encoding="utf-8", errors="replace") as fh:
            blocked = re.search(r"^\s*Disallow:\s*/\s*$", fh.read(), re.M)
    except OSError:
        blocked = None
    if not blocked:
        out.append(finding("DEMO-ROBOTS", "LOW", "robots.txt", 0))
    out.sort(key=lambda f: (SEVERITIES.index(f["severity"]), f["file"], f["line"]))
    return stats, out


def report(stats, findings, as_json):
    count = {s: sum(1 for f in findings if f["severity"] == s) for s in SEVERITIES}
    blocked = count["HIGH"] > 0
    if as_json:
        print(json.dumps({"files_scanned": stats["files"], "summary": count, "blocked": blocked,
                          "warnings": stats["warnings"], "findings": findings}, ensure_ascii=False, indent=2))
        return blocked
    print("Demo check: %d HTML files, %d findings (HIGH %d, MEDIUM %d, LOW %d)"
          % (stats["files"], len(findings), count["HIGH"], count["MEDIUM"], count["LOW"]))
    for w in stats["warnings"]:
        print("WARNING: " + w)
    for f in findings:
        where = "%s:%d" % (f["file"], f["line"]) if f["line"] else f["file"]
        print("\n[%s] %s  %s\n  %s\n  Fix: %s" % (f["severity"], f["rule"], where, f["message"], f["fix"]))
        if f["code"]:
            print("  > " + f["code"])
    print("\nResult: " + ("BLOCKED (fix every HIGH before showing the client)" if blocked else "PASS (0 high)"))
    return blocked


SAMPLE = """<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8"><title>Padaria</title>
<script async src="https://www.googletagmanager.com/gtag/js?id=G-XXXX"></script></head>
<body>
<h1>{{BUSINESS_NAME}}</h1>
<p>Lorem ipsum dolor sit amet.</p>
<a href="https://wa.me/+55 (11) 9999-0000">WhatsApp</a>
<img src="https://example.com/stock-bakery.jpg">
<blockquote class="testimonial"><p>Melhor pão da cidade!</p><footer>Maria</footer></blockquote>
<p>TODO: horário</p>
</body></html>
"""


def main():
    ap = argparse.ArgumentParser(description="Check a client site demo before showing it to the client.")
    ap.add_argument("path", nargs="?", help="demo folder or a single HTML file")
    ap.add_argument("--json", action="store_true", help="JSON output")
    ap.add_argument("--sample", action="store_true", help="run on a built-in demo full of problems")
    args = ap.parse_args()
    if args.sample:
        with tempfile.TemporaryDirectory() as tmp:
            with open(os.path.join(tmp, "index.html"), "w", encoding="utf-8") as fh:
                fh.write(SAMPLE)
            report(*check(tmp), as_json=args.json)
        return 0
    if not args.path or not os.path.exists(args.path):
        ap.print_usage(sys.stderr)
        print("error: give an existing demo folder or HTML file, or --sample", file=sys.stderr)
        return 2
    return 1 if report(*check(args.path), as_json=args.json) else 0


if __name__ == "__main__":
    sys.exit(main())
