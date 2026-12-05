#!/usr/bin/env python3
"""new_project.py - start a PHP project for Hostinger from the kit's starter.

Stdlib only. Copies assets/starter into the project folder and writes the two .htaccess files
from the kit's templates (the repo-root one and public_html's, plus the front-controller rule).
Never overwrites: a file that already exists is kept and listed as skipped.

Layout created: routes in app/routes.php -> Http/Controllers -> Services -> Repositories (SQL),
Schemas (allow-list + validation), Http/Middleware (auth, csrf, rate limit), GET /health,
database/migrations + database/seeds (run once) with tools/migrate.php, .env outside the web root.

Usage:
  python new_project.py <project-folder> --dry-run
  python new_project.py <project-folder>

Exit: 0 = done; 2 = usage error.
"""
import argparse
import os
import shutil
import sys

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(errors="replace")

ASSETS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
STARTER = os.path.join(ASSETS, "starter")
FRONT_CONTROLLER = """
# Front controller: every URL that is not a real file goes to index.php (app/routes.php decides)
RewriteCond %{REQUEST_FILENAME} !-f
RewriteRule ^ index.php [L]
"""


def read(name):
    with open(os.path.join(ASSETS, name), encoding="utf-8") as fh:
        return fh.read()


def plan(dest):
    """List of (relative path, source file or None, generated text or None)."""
    items = []
    for root, _dirs, files in os.walk(STARTER):
        for name in files:
            src = os.path.join(root, name)
            items.append((os.path.relpath(src, STARTER), src, None))
    items.append((".htaccess", None, read("htaccess-repo-root.txt")))
    public = read("htaccess.txt").rstrip("\n") + "\n" + FRONT_CONTROLLER
    items.append((os.path.join("public_html", ".htaccess"), None, public))
    return sorted(items)


def main():
    ap = argparse.ArgumentParser(description="Start a PHP project for Hostinger from the kit's starter.")
    ap.add_argument("project", help="project folder (created if missing)")
    ap.add_argument("--dry-run", action="store_true", help="only list what would be created")
    args = ap.parse_args()
    if not os.path.isdir(STARTER):
        print("error: starter not found at " + STARTER, file=sys.stderr)
        return 2
    dest = os.path.abspath(args.project)
    created, skipped = [], []
    for rel, src, text in plan(dest):
        target = os.path.join(dest, rel)
        if os.path.exists(target):
            skipped.append(rel)
            continue
        created.append(rel)
        if args.dry_run:
            continue
        os.makedirs(os.path.dirname(target), exist_ok=True)
        if src:
            shutil.copyfile(src, target)
        else:
            with open(target, "w", encoding="utf-8", newline="\n") as fh:
                fh.write(text)
    verb = "Would create" if args.dry_run else "Created"
    print("%s %d files in %s" % (verb, len(created), dest))
    for rel in created:
        print("  + " + rel.replace(os.sep, "/"))
    for rel in skipped:
        print("  = " + rel.replace(os.sep, "/") + " (already exists, kept)")
    if not args.dry_run and created:
        print("\nNext: copy .env.example to .env and fill it (never commit it); create the database;")
        print("      php tools/migrate.php; php tools/create-admin.php;")
        print("      php -S localhost:8000 -t public_html public_html/index.php")
    return 0


if __name__ == "__main__":
    sys.exit(main())
