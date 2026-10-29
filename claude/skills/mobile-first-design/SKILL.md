---
name: mobile-first-design
description: Builds and reviews responsive front-ends mobile-first - phone CSS first, min-width breakpoints, 16px form fields, 48px touch targets, no horizontal scroll, sized and lazy images - with a look specific to the business instead of the generic AI template style. Use when creating a new page, landing page or template, reworking a layout, when a site "breaks on mobile" or "looks generic", or when the user asks for a mobile or design review. Not needed for small tweaks such as changing a text, a color or one CSS value.
---

# Mobile-first design

Most visitors arrive on a phone. Build for 360px first and let wider screens add layout, never the other way round.

## Workflow

1. **Direction first.** Collect the real material: logo, brand colours, photos, the audience, what the visitor must do (call, WhatsApp, book, buy). Read [references/no-ai-look.md](references/no-ai-look.md) before choosing styles. For the visual concept itself, use the `frontend-design` skill; this skill makes it hold up on a phone.
2. **Start the CSS from [assets/base.css](assets/base.css)**, or write it the same way: phone rules in the base, `@media (min-width: ...)` adds columns and spacing.
3. **Build at 360px**, then check 768, 1024 and 1440.
4. **Run the checker:** `python scripts/mobile_first_checker.py <site-folder>` (`--json` for machine output). Fix every HIGH; review each MEDIUM and LOW.
5. **Look at it.** Full-page screenshots at 390px and 1280px (`full-page-screenshot` skill) or the browser's device mode. No horizontal scroll, every button easy to tap, text readable without zoom.
6. **Accessibility:** run `a11y-audit` for contrast and keyboard use.

Details for each rule: [references/mobile-first-rules.md](references/mobile-first-rules.md).

## Rules

| Area | Do | Avoid |
|---|---|---|
| Viewport | `<meta name="viewport" content="width=device-width, initial-scale=1">` | `user-scalable=no`, `maximum-scale=1` |
| Breakpoints | base = phone; `min-width` 40rem and 64rem | `max-width` queries that shrink a desktop layout |
| Widths | `max-width` + `width: 100%`, grid/flex | fixed widths above 360px |
| Text | body 1rem, headings with `clamp()`, lines up to ~65ch | text under 12px |
| Forms | inputs at 16px+, right `type`/`inputmode`/`autocomplete`, visible labels | placeholder as the only label |
| Touch | targets 48px high, 8px apart | tiny links packed together |
| Images | `width`/`height`, `loading="lazy"` below the fold, `srcset` | full-size photos on phones |
| Tables | wrapper with `overflow-x: auto`, or cards on phones | tables wider than the screen |
| Look | brand colours, real photos, specific copy, one accent | default purple gradient, emoji headings, filler copy |

## Example

Request: "make the services page for the barbershop".

1. Material: logo, black and copper colours, 6 real photos, main action = book on WhatsApp.
2. `base.css` tokens set to the brand; services as a one-column list on phones, `.grid--2` from 640px.
3. `python scripts/mobile_first_checker.py site/` prints `Result: PASS (0 high)`, with one LOW (an emoji in a heading), which is then removed.
4. Screenshots at 390px and 1280px shown to the user before saying it is done.

Commands:

```bash
python scripts/mobile_first_checker.py site/            # check a site folder or one file
python scripts/mobile_first_checker.py site/ --json     # machine-readable output
python scripts/mobile_first_checker.py --sample         # see it on a built-in desktop-first page
```
