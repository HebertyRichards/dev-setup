#!/usr/bin/env python3
"""new_demo.py - create the starting point of a client site demo from a brief (JSON).

Stdlib only. Fills assets/demo-template.html with the client's data, picks a readable text
colour for the brand colour (WCAG contrast), and writes:
  <out>/<slug>/index.html   demo page (noindex, demo banner, mobile-first)
  <out>/<slug>/robots.txt   keeps search engines out
The brief itself is NOT copied into the demo folder: that folder may be published, and the
brief holds the client's contact data.

Usage:
  python new_demo.py --example brief.json        # write an example brief (UTF-8) to fill in
  python new_demo.py --brief brief.json --out demos
  python new_demo.py --sample                    # build the example into a temp folder

Exit: 0 = created; 1 = brief has errors; 2 = usage error.
"""
import argparse
import html
import json
import os
import re
import sys
import tempfile
import unicodedata

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(errors="replace")

HERE = os.path.dirname(os.path.abspath(__file__))
TEMPLATE = os.path.join(HERE, "..", "assets", "demo-template.html")

EXAMPLE_BRIEF = {
    "business_name": "Barbearia Navalha de Ouro",
    "segment": "barbershop",
    "language": "pt-BR",
    "city": "Campinas - SP",
    "address": "Rua Barão de Jaguara, 1200 - Centro, Campinas - SP",
    "tagline": "Corte e barba sem fila: agende pelo WhatsApp e seja atendido na hora marcada.",
    "main_action": "whatsapp",
    "whatsapp": "55 19 99999-0000",
    "action_url": "",
    "hours": "Ter a Sáb, 9h às 20h",
    "instagram": "@navalhadeouro",
    "primary_color": "#1f2a2e",
    "accent_color": "#b87333",
    "services": [
        {"name": "Corte masculino", "price": "R$ 45", "description": "Tesoura ou máquina, com lavagem."},
        {"name": "Barba completa", "price": "R$ 35", "description": "Toalha quente e navalha."},
        {"name": "Corte + barba", "price": "R$ 70"},
    ],
}

LABELS = {
    "pt-BR": {
        "whatsapp": "Chamar no WhatsApp", "call": "Ligar agora", "book": "Agendar horário",
        "order": "Fazer pedido", "banner": "Demonstração criada para {name}. Não é o site oficial.",
        "services": "Serviços", "hours": "Horário", "where": "Onde estamos", "about": "Sobre",
        "gallery": "Fotos", "reviews": "O que dizem os clientes", "example": "Exemplo",
        "map": "Abrir no mapa",
    },
    "en": {
        "whatsapp": "Message us on WhatsApp", "call": "Call now", "book": "Book a time",
        "order": "Order now", "banner": "Demo made for {name}. Not the official website.",
        "services": "Services", "hours": "Opening hours", "where": "Find us", "about": "About us",
        "gallery": "Photos", "reviews": "What customers say", "example": "Example",
        "map": "Open in Maps",
    },
}
REQUIRED = ("business_name", "segment", "city", "main_action", "primary_color", "services")
HEX = re.compile(r"#[0-9a-fA-F]{6}")


def slugify(text):
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-") or "demo"


def luminance(hex_color):
    r, g, b = (int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5))
    lin = [c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4 for c in (r, g, b)]
    return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2]


def contrast(a, b):
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def phone_digits(brief):
    return re.sub(r"\D", "", brief.get("whatsapp") or brief.get("phone") or "")


def check_brief(brief):
    errors, warnings = [], []
    for key in REQUIRED:
        if not brief.get(key):
            errors.append("missing field: " + key)
    for key in ("primary_color", "accent_color"):
        color = brief.get(key, "")
        if color and not HEX.fullmatch(color):
            errors.append("%s must be #RRGGBB, got %s" % (key, color))
    action = brief.get("main_action")
    if action and action not in ("whatsapp", "call", "book", "order"):
        errors.append("main_action must be whatsapp, call, book or order")
    phone = phone_digits(brief)
    if action in ("whatsapp", "call") and not phone:
        errors.append("main_action %s needs a whatsapp or phone number" % action)
    elif phone and not 10 <= len(phone) <= 15:
        errors.append("phone/whatsapp must have country code + area code + number (10 to 15 digits)")
    elif phone and brief.get("language", "pt-BR") == "pt-BR" and not phone.startswith("55"):
        warnings.append("Brazilian number without country code 55: wa.me links need it")
    if action in ("book", "order") and not str(brief.get("action_url", "")).startswith("https://"):
        errors.append("main_action %s needs action_url starting with https://" % action)
    services = brief.get("services") or []
    if not isinstance(services, list) or not all(isinstance(s, dict) and s.get("name") for s in services):
        errors.append("services must be a list of objects with at least a name")
    if brief.get("language", "pt-BR") not in LABELS:
        errors.append("language must be one of: " + ", ".join(LABELS))
    return errors, warnings


def build(brief):
    lang = brief.get("language", "pt-BR")
    t = LABELS[lang]
    e = lambda v: html.escape(str(v or ""), quote=True)
    primary = brief["primary_color"].lower()
    on_primary = max(("#ffffff", "#111111"), key=lambda c: contrast(primary, c))
    ratio = contrast(primary, on_primary)
    phone = phone_digits(brief)
    action = brief["main_action"]
    href = {"whatsapp": "https://wa.me/" + phone, "call": "tel:+" + phone}.get(action, brief.get("action_url", ""))
    services = "\n".join(
        '      <li class="service"><span class="service__name">%s</span>%s%s</li>' % (
            e(s["name"]),
            '<span class="service__price">%s</span>' % e(s["price"]) if s.get("price") else "",
            '<p class="service__desc">%s</p>' % e(s["description"]) if s.get("description") else "")
        for s in brief["services"])
    handle = str(brief.get("instagram", "")).strip().lstrip("@")
    social = ('      <p><a href="https://www.instagram.com/%s/" rel="noopener">@%s</a></p>' % (e(handle), e(handle))
              if re.fullmatch(r"[A-Za-z0-9._]{1,30}", handle) else "")
    address = brief.get("address") or brief["city"]
    values = {
        "LANG": e(lang), "BUSINESS_NAME": e(brief["business_name"]), "SEGMENT": e(brief["segment"]),
        "TAGLINE": e(brief.get("tagline") or "TODO: one specific sentence - what, where, why this place"),
        "CITY": e(brief["city"]), "ADDRESS": e(address),
        "HOURS": e(brief.get("hours") or "TODO: opening hours"),
        "PRIMARY": primary, "ON_PRIMARY": on_primary, "ACCENT": e((brief.get("accent_color") or primary).lower()),
        "CTA_HREF": e(href), "CTA_LABEL": e(t[action]), "BANNER": e(t["banner"].format(name=brief["business_name"])),
        "SERVICES_TITLE": e(t["services"]), "HOURS_TITLE": e(t["hours"]), "WHERE_TITLE": e(t["where"]),
        "ABOUT_TITLE": e(t["about"]), "GALLERY_TITLE": e(t["gallery"]), "REVIEWS_TITLE": e(t["reviews"]),
        "EXAMPLE_TAG": e(t["example"]), "MAP_LABEL": e(t["map"]),
        "MAPS_HREF": e("https://www.google.com/maps/search/?api=1&query=" + re.sub(r"\s+", "+", address)),
        "SERVICES": services, "SOCIAL": social,
    }
    with open(TEMPLATE, encoding="utf-8") as fh:
        page = fh.read()
    page = re.sub(r"\{\{(\w+)\}\}", lambda m: values.get(m.group(1), m.group(0)), page)
    return page, on_primary, ratio


def create(brief, out_dir):
    errors, warnings = check_brief(brief)
    for w in warnings:
        print("WARNING: " + w)
    if errors:
        for err in errors:
            print("ERROR: " + err)
        return 1
    page, on_primary, ratio = build(brief)
    folder = os.path.join(out_dir, slugify(brief["business_name"]))
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(page)
    with open(os.path.join(folder, "robots.txt"), "w", encoding="utf-8") as fh:
        fh.write("User-agent: *\nDisallow: /\n")
    print("Demo created: " + os.path.join(folder, "index.html"))
    print("Text on brand colour %s: %s (contrast %.1f:1)%s" % (
        brief["primary_color"], on_primary, ratio,
        "" if ratio >= 4.5 else "  WARNING: below 4.5:1, darken the brand colour for buttons"))
    print("Next: replace every TODO with real content (references/segments.md), then run demo_validator.py")
    return 0


def main():
    ap = argparse.ArgumentParser(description="Create a client site demo from a JSON brief.")
    ap.add_argument("--brief", help="brief JSON file (see --example)")
    ap.add_argument("--out", default="demos", help="output folder (default: demos)")
    ap.add_argument("--example", nargs="?", const="-", metavar="FILE",
                    help="write an example brief to FILE in UTF-8 (no FILE: print it)")
    ap.add_argument("--sample", action="store_true", help="build the example brief into a temp folder")
    args = ap.parse_args()
    if args.example:
        text = json.dumps(EXAMPLE_BRIEF, ensure_ascii=False, indent=2) + "\n"
        if args.example == "-":
            sys.stdout.write(text)
        else:
            with open(args.example, "w", encoding="utf-8") as fh:
                fh.write(text)
            print("Example brief written to " + args.example)
        return 0
    if args.sample:
        with tempfile.TemporaryDirectory() as tmp:
            return create(EXAMPLE_BRIEF, tmp)
    if not args.brief:
        ap.print_usage(sys.stderr)
        print("error: give --brief, --example or --sample", file=sys.stderr)
        return 2
    try:
        with open(args.brief, encoding="utf-8-sig") as fh:  # -sig: accepts the BOM PowerShell adds
            brief = json.load(fh)
    except (OSError, ValueError) as exc:
        print("error: cannot read brief: %s" % exc, file=sys.stderr)
        return 2
    if not isinstance(brief, dict):
        print("error: the brief must be a JSON object", file=sys.stderr)
        return 2
    return create(brief, args.out)


if __name__ == "__main__":
    sys.exit(main())
