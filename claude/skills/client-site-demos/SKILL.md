---
name: client-site-demos
description: Builds a one-page website demo of a client's own business (barbershop, restaurant, clinic, shop...) to show them how their site could look before they hire - from a short intake to a mobile-first page with their name, services, prices, hours and WhatsApp button, clearly marked as a demo and hidden from search engines. Use when the user wants to pitch a site to a local business, make a "preview", "mockup", "proposal" or "template" of a client's site, or reuse a demo structure for another client in the same niche.
---

# Client site demos

A demo sells when the owner sees **their** business on a phone: their name, their prices, their street, their WhatsApp. Generic beauty does not sell; specifics do.

## Workflow

1. **Intake.** Ask the questions in [references/intake.md](references/intake.md). Write the brief: `python scripts/new_demo.py --example brief.json`, then fill it in. Keep `brief.json` outside the demo folder (it holds the client's contact data).
2. **Blueprint.** Read the segment in [references/segments.md](references/segments.md): first screen, main action, sections, and the advertising rules for regulated professions (health, law, real estate).
3. **Generate:** `python scripts/new_demo.py --brief brief.json --out demos`. It writes `demos/<slug>/index.html` (single file, mobile-first, noindex, demo banner) and `robots.txt`, and picks white or dark text for the brand colour by contrast.
4. **Fill every TODO** with the client's real material: about text in the owner's words, their photos, a real public review (marked `data-real`) or the example tag. Follow `mobile-first-design` and its `references/no-ai-look.md`; use `impeccable` for the visual direction and `unslop` to strip AI-sounding copy. Keep the banner and the noindex meta.
5. **Validate:** `python scripts/demo_validator.py demos/<slug>` and `python <mobile-first-design>/scripts/mobile_first_checker.py demos/<slug>`. Fix every HIGH. `--json` gives machine output.
6. **Show it.** Full-page screenshots at 390px and 1280px (`full-page-screenshot`), or a password-protected link. Rules for publishing and for the hand-over: [references/ethics-and-publishing.md](references/ethics-and-publishing.md).

## Rules

| Rule | Why |
|---|---|
| Banner "demo made for X, not the official site" stays until the client signs | nobody mistakes it for the real site |
| `noindex` meta + `robots.txt` Disallow | Google does not list it under the client's name |
| Never invent reviews, numbers, awards or certifications | it is deceptive advertising; mark examples as examples |
| Photos: the client's own, or licensed ones marked as illustrative | no hotlinking, no images taken from competitors |
| Main action is the client's real channel (wa.me, tel:, booking link) | the owner tests it on the spot |
| No forms collecting data and no analytics in a demo | LGPD: nobody agreed to it |
| Regulated professions follow their council's advertising rules | the client can be punished for the demo's claims |

## Reusing a demo for the next client

The template is the structure; the content is not reusable. For a second barbershop, run `new_demo.py` with the new brief and write the TODO sections again from that owner's material. Copying the first client's texts makes both pages generic.

## Example

Request: "make a demo for the barbershop on Rua Barão de Jaguara, they only use Instagram".

1. Intake from their Instagram and a short chat: name, prices, hours, WhatsApp, black and copper colours.
2. `python scripts/new_demo.py --brief brief.json --out demos` → `Text on brand colour #1f2a2e: #ffffff (contrast 14.7:1)`.
3. About text from the owner's own caption, 4 photos from their profile (with permission), one Google review copied with `data-real`.
4. `demo_validator.py` → `Result: PASS (0 high)`; mobile checker PASS.
5. Two screenshots sent on WhatsApp with a one-line pitch.

Commands:

```bash
python scripts/new_demo.py --example brief.json            # brief to fill in (keep it outside demos/)
python scripts/new_demo.py --brief brief.json --out demos  # generate demos/<slug>/
python scripts/demo_validator.py demos/<slug>              # fix every HIGH before showing it
python scripts/demo_validator.py --sample                  # see it on a built-in bad demo
```
