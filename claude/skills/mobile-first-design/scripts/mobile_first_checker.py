#!/usr/bin/env python3
"""mobile_first_checker.py - check HTML/CSS/PHP templates for mobile-first and "AI look" problems.

Stdlib only. Static heuristics: it does not replace looking at the page at 360px.

Usage:
  python mobile_first_checker.py path/to/site          # folder or single file
  python mobile_first_checker.py path/to/site --json
  python mobile_first_checker.py --sample              # built-in desktop-first page

Exit: 0 = no HIGH finding; 1 = HIGH found; 2 = usage error.
"""
import argparse
import json
import os
import re
import sys
import tempfile

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(errors="replace")

SEVERITIES = ("HIGH", "MEDIUM", "LOW")
SKIP_DIRS = {"node_modules", "vendor", ".git"}
MARKUP_EXT = (".html", ".htm", ".php", ".phtml", ".twig")
I = re.IGNORECASE

GENERIC_PHRASES = [
    "lorem ipsum", "welcome to our website", "unlock the power", "elevate your", "seamless experience",
    "cutting-edge", "to the next level", "revolutionize", "your success is our mission",
    "bem-vindo ao nosso site", "bem vindo ao nosso site", "solucoes inovadoras", "soluções inovadoras",
    "ao proximo nivel", "ao próximo nível", "transforme seu negocio",
    "transforme seu negócio", "excelencia e qualidade", "excelência e qualidade", "qualidade e excelencia",
    "qualidade e excelência", "experiencia unica", "experiência única", "compromisso com a excelencia",
    "compromisso com a excelência", "sua satisfacao e nossa prioridade", "sua satisfação é nossa prioridade",
]
AI_PURPLES = ("#667eea", "#764ba2", "#6366f1", "#8b5cf6", "#a855f7", "#7c3aed", "#4f46e5", "#9333ea")
EMOJI = re.compile("[\U0001F300-\U0001FAFF☀-➿]")

RULES = {
    "VIEWPORT-01": ("Page without <meta name=\"viewport\">: phones render it as a zoomed-out desktop page.",
                    "Add <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">."),
    "ZOOM-01": ("Viewport blocks zoom (user-scalable=no / maximum-scale=1): fails WCAG 1.4.4.",
                "Use only width=device-width, initial-scale=1."),
    "MQ-01": ("Desktop-first CSS: only max-width media queries.",
              "Write the base CSS for phones and add layout with @media (min-width: ...)."),
    "MQ-02": ("Mostly max-width media queries (desktop-first mixed in).",
              "Move rules into the base (phone) and min-width queries."),
    "WIDTH-01": ("Fixed width above 360px outside a media query: overflows on phones.",
                 "Use max-width with width: 100% (or a min-width query for larger screens)."),
    "INPUT-01": ("Form field font-size under 16px: iPhone zooms in on focus.",
                 "Use font-size: 1rem (16px) or more on input, select and textarea."),
    "FONT-01": ("Text under 12px: hard to read on a phone.",
                "Use at least 0.75rem; body text 1rem."),
    "OVERFLOW-01": ("overflow-x: hidden on html/body hides a horizontal-scroll bug.",
                    "Find the element wider than the screen and fix its width instead."),
    "IMG-01": ("<img> without alt.",
               "Describe the image in alt (alt=\"\" only for decoration)."),
    "IMG-02": ("Images without width/height: the layout jumps while loading.",
               "Set width and height attributes (CSS can still resize them)."),
    "IMG-03": ("Images below the fold without loading=\"lazy\".",
               "Add loading=\"lazy\" to every image except the first one or two."),
    "TABLE-01": ("Table with no horizontal-scroll wrapper: breaks narrow screens.",
                 "Wrap it in a div with overflow-x: auto."),
    "SLOP-TEXT": ("Generic filler copy that reads as AI-written.",
                  "Replace it with something specific to this business (who, what, where, proof)."),
    "SLOP-GRADIENT": ("Default AI purple/indigo gradient.",
                      "Derive colours from the brand; one accent colour is usually enough."),
    "SLOP-EMOJI": ("Emoji used as heading decoration.",
                   "Use real icons or none; let the words carry the heading."),
}


def finding(rule, severity, path, line, code=""):
    message, fix = RULES[rule]
    return {"rule": rule, "severity": severity, "file": path, "line": line,
            "message": message, "fix": fix, "code": code.strip()[:160]}


def line_of(text, pos):
    return text.count("\n", 0, pos) + 1


def css_rules(css, offset_line=1):
    """Yield (media_prelude_or_None, selector, body, line) for each style rule."""
    css = re.sub(r"/\*.*?\*/", lambda m: "\n" * m.group(0).count("\n"), css, flags=re.S)
    stack, start = [], 0
    for m in re.finditer(r"[{}]", css):
        if m.group(0) == "{":
            prelude = css[start:m.start()].strip()
            prelude = prelude.split(";")[-1].strip()
            kind = "media" if prelude.lower().startswith("@media") else ("at" if prelude.startswith("@") else "rule")
            stack.append((kind, prelude, m.end(), line_of(css, m.start()) + offset_line - 1))
        elif stack:
            kind, prelude, body_start, line = stack.pop()
            if kind == "rule":
                media = next((p for k, p, _, _ in reversed(stack) if k == "media"), None)
                yield media, prelude, css[body_start:m.start()], line
        start = m.end()


def px(value):
    """Size in px for '480px', '1rem', '0.7em' (rem/em = 16px); None for %, vw, auto..."""
    m = re.match(r"\s*([\d.]+)\s*(px|rem|em)\b", value, I)
    if not m:
        return None
    n = float(m.group(1))
    return n if m.group(2).lower() == "px" else n * 16


def check_css(rel, css, offset_line, out, stats):
    for cond in re.findall(r"@media([^{]*)\{", css, I):
        if re.search(r"max-width|width\s*<", cond, I):
            stats["max"] += 1
        if re.search(r"min-width|width\s*>", cond, I):
            stats["min"] += 1
    for media, selector, body, line in css_rules(css, offset_line):
        decls = dict((k.strip().lower(), v.strip()) for k, v in
                     (d.split(":", 1) for d in body.split(";") if ":" in d))
        if decls.get("overflow-x", decls.get("overflow", "")).lower() in ("auto", "scroll"):
            stats["overflow_x"] = True   # a scroll wrapper exists (for tables)
        if media is None:
            for prop in ("width", "min-width"):
                size = px(decls.get(prop, ""))
                if size and size > 360:
                    out.append(finding("WIDTH-01", "MEDIUM", rel, line, "%s { %s: %s }" % (selector, prop, decls[prop])))
        size = px(decls.get("font-size", ""))
        if size is not None:
            if re.search(r"\b(input|select|textarea)\b", selector, I) and size < 16:
                out.append(finding("INPUT-01", "MEDIUM", rel, line, "%s { font-size: %s }" % (selector, decls["font-size"])))
            elif size < 12:
                out.append(finding("FONT-01", "MEDIUM", rel, line, "%s { font-size: %s }" % (selector, decls["font-size"])))
        if re.search(r"(^|[\s,])(html|body)\b", selector, I) and decls.get("overflow-x", "").lower() == "hidden":
            out.append(finding("OVERFLOW-01", "MEDIUM", rel, line, "%s { overflow-x: hidden }" % selector))
        bg = decls.get("background", "") + decls.get("background-image", "")
        if "gradient" in bg.lower() and any(c in bg.lower() for c in AI_PURPLES):
            out.append(finding("SLOP-GRADIENT", "LOW", rel, line, "%s { %s }" % (selector, bg)))


def check_markup(rel, text, out, stats):
    is_page = re.search(r"<head\b|<html\b", text, I)
    viewport = re.search(r"<meta[^>]+name\s*=\s*['\"]viewport['\"][^>]*>", text, I)
    if is_page and not viewport:
        out.append(finding("VIEWPORT-01", "HIGH", rel, line_of(text, is_page.start())))
    if viewport and re.search(r"user-scalable\s*=\s*(no|0)|maximum-scale\s*=\s*1(\.0)?\b", viewport.group(0), I):
        out.append(finding("ZOOM-01", "HIGH", rel, line_of(text, viewport.start()), viewport.group(0)))
    imgs = list(re.finditer(r"<img\b[^>]*>", text, I))
    for m in imgs:
        if not re.search(r"\balt\s*=", m.group(0), I):
            out.append(finding("IMG-01", "HIGH", rel, line_of(text, m.start()), m.group(0)))
    no_size = [m for m in imgs if not (re.search(r"\bwidth\s*=", m.group(0), I) and re.search(r"\bheight\s*=", m.group(0), I))]
    if no_size:
        out.append(finding("IMG-02", "MEDIUM", rel, line_of(text, no_size[0].start()),
                           "%d of %d images" % (len(no_size), len(imgs))))
    not_lazy = [m for m in imgs[2:] if not re.search(r"loading\s*=\s*['\"]lazy", m.group(0), I)]
    if not_lazy:
        out.append(finding("IMG-03", "MEDIUM", rel, line_of(text, not_lazy[0].start()),
                           "%d images" % len(not_lazy)))
    table = re.search(r"<table\b", text, I)
    if table:
        stats["tables"].append((rel, line_of(text, table.start())))
    # Tailwind: max-* variants are desktop-first, plain sm:/md: are mobile-first
    stats["max"] += len(re.findall(r"\bmax-(?:sm|md|lg|xl|2xl):", text))
    stats["min"] += len(re.findall(r"(?<![\w-])(?:sm|md|lg|xl|2xl):", text))
    plain = re.sub(r"<(script|style)\b.*?</\1>", " ", text, flags=re.S | I)
    plain = re.sub(r"<[^>]+>", " ", plain).lower()
    for phrase in GENERIC_PHRASES:
        pos = plain.find(phrase)
        if pos >= 0:
            m = re.search(re.escape(phrase), text, I)
            out.append(finding("SLOP-TEXT", "LOW", rel, line_of(text, m.start()) if m else 1, phrase))
    for m in re.finditer(r"<h[1-3]\b[^>]*>\s*(.)", text, I | re.S):
        if EMOJI.match(m.group(1)):
            out.append(finding("SLOP-EMOJI", "LOW", rel, line_of(text, m.start()), m.group(0)))


def check(root):
    out, files = [], 0
    stats = {"max": 0, "min": 0, "overflow_x": False, "tables": [], "first_css": None}
    paths = []
    if os.path.isfile(root):
        paths.append(root)
    else:
        for d, dirs, fs in os.walk(root):
            dirs[:] = [x for x in dirs if x not in SKIP_DIRS]
            paths += [os.path.join(d, f) for f in fs]
    for path in sorted(paths):
        name = path.lower()
        if not name.endswith(MARKUP_EXT + (".css",)):
            continue
        rel = os.path.basename(path) if os.path.isfile(root) else os.path.relpath(path, root).replace("\\", "/")
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
        files += 1
        if name.endswith(".css"):
            stats["first_css"] = stats["first_css"] or rel
            check_css(rel, text, 1, out, stats)
        else:
            check_markup(rel, text, out, stats)
            for m in re.finditer(r"<style\b[^>]*>(.*?)</style>", text, I | re.S):
                stats["first_css"] = stats["first_css"] or rel
                check_css(rel, m.group(1), line_of(text, m.start(1)), out, stats)
    if stats["max"] and not stats["min"]:
        out.append(finding("MQ-01", "HIGH", stats["first_css"] or "-", 1,
                           "%d max-width, 0 min-width" % stats["max"]))
    elif stats["max"] > stats["min"]:
        out.append(finding("MQ-02", "MEDIUM", stats["first_css"] or "-", 1,
                           "%d max-width, %d min-width" % (stats["max"], stats["min"])))
    if stats["tables"] and not stats["overflow_x"]:
        rel, line = stats["tables"][0]
        out.append(finding("TABLE-01", "MEDIUM", rel, line))
    out.sort(key=lambda f: (SEVERITIES.index(f["severity"]), f["file"], f["line"]))
    return files, out


def report(files, findings, as_json):
    count = {s: sum(1 for f in findings if f["severity"] == s) for s in SEVERITIES}
    if as_json:
        print(json.dumps({"files_scanned": files, "summary": count, "blocked": count["HIGH"] > 0,
                          "findings": findings}, ensure_ascii=False, indent=2))
        return count["HIGH"] > 0
    print("Mobile-first check: %d files, %d findings (HIGH %d, MEDIUM %d, LOW %d)"
          % (files, len(findings), count["HIGH"], count["MEDIUM"], count["LOW"]))
    for f in findings:
        print("\n[%s] %s  %s:%d\n  %s\n  Fix: %s" % (
            f["severity"], f["rule"], f["file"], f["line"], f["message"], f["fix"]))
        if f["code"]:
            print("  > " + f["code"])
    print("\nResult: " + ("BLOCKED (fix every HIGH)" if count["HIGH"] else "PASS (0 high)"))
    if count["MEDIUM"] or count["LOW"]:
        print("MEDIUM and LOW do not block; LOW items are taste checks against the generic AI look.")
    return count["HIGH"] > 0


SAMPLE = """<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8"><title>Demo</title>
<style>
.container { width: 1200px; margin: 0 auto; }
input { font-size: 13px; }
body { overflow-x: hidden; }
.hero { background: linear-gradient(135deg, #667eea 0%, #764ba2 100%); }
@media (max-width: 768px) { .container { width: 100%; } }
</style></head>
<body><div class="container">
<h1>🚀 Bem-vindo ao nosso site</h1>
<p>Soluções inovadoras para levar seu negócio ao próximo nível.</p>
<img src="a.jpg"><img src="b.jpg" alt="Fachada"><img src="c.jpg" alt="Equipe">
<table><tr><td>Plano</td><td>Preço</td></tr></table>
</div></body></html>
"""


def main():
    ap = argparse.ArgumentParser(description="Check HTML/CSS/PHP templates for mobile-first and AI-look problems.")
    ap.add_argument("path", nargs="?", help="site folder or a single file")
    ap.add_argument("--json", action="store_true", help="JSON output")
    ap.add_argument("--sample", action="store_true", help="check a built-in desktop-first page")
    args = ap.parse_args()
    if args.sample:
        with tempfile.TemporaryDirectory() as tmp:
            with open(os.path.join(tmp, "index.html"), "w", encoding="utf-8") as fh:
                fh.write(SAMPLE)
            report(*check(tmp), args.json)
        return 0
    if not args.path:
        ap.print_usage(sys.stderr)
        print("error: give a folder, a file, or --sample", file=sys.stderr)
        return 2
    if not os.path.exists(args.path):
        print("error: path not found: " + args.path, file=sys.stderr)
        return 2
    return 1 if report(*check(args.path), args.json) else 0


if __name__ == "__main__":
    sys.exit(main())
