# Mobile-first rules in detail

## Contents
- Breakpoints and layout
- Typography
- Touch and navigation
- Forms
- Images and media
- Tables
- Viewport height and safe areas
- Performance on mobile networks
- What to check by eye

## Breakpoints and layout

- The base stylesheet is the phone layout: one column, full-width blocks, `padding-inline: 1rem`.
- Add layout with `@media (min-width: 40rem)` (640px) and `@media (min-width: 64rem)` (1024px). Add a third breakpoint only when the content needs it.
- Use `rem` in media queries so they follow the user's font size.
- Prefer grid and flex with `gap` over floats and fixed widths. `grid-template-columns: 1fr` on phones, more columns in the queries.
- Containers: `width: 100%; max-width: 72rem; margin-inline: auto`.
- Never fix a horizontal-scroll bug with `overflow-x: hidden` on `html`/`body`: find the wide element (usually a fixed width, a long URL, a table or an image without `max-width`).

## Typography

- Body text 1rem (16px) minimum; line height 1.5 to 1.7; line length up to about 65ch.
- Headings scale with `clamp(min, preferred, max)` so they need no breakpoint.
- At most two font families; load them with `font-display: swap`. A system font stack is a valid choice.
- `text-wrap: balance` on headings avoids one-word last lines.

## Touch and navigation

- Interactive targets at least 48px high (Material: 48dp, Apple: 44pt; WCAG 2.2 AA minimum is 24px) and about 8px apart.
- Keep the main action visible on phones: a fixed bottom bar or a button in the first screen for "WhatsApp", "Call" or "Book".
- Small sites: a short menu, or a toggle button with `aria-expanded`. Avoid mega-menus and hover-only menus (there is no hover on touch screens).
- Phone and WhatsApp links: `<a href="tel:+5511999999999">`, `<a href="https://wa.me/5511999999999">`.

## Forms

- Font size 16px or more on `input`, `select` and `textarea`, or iPhone zooms in on focus.
- Correct keyboards: `type="email"`, `type="tel"`, `inputmode="numeric"` for codes and CEP.
- `autocomplete` attributes (`name`, `email`, `tel`, `postal-code`) to fill forms in one tap.
- Visible labels; placeholders are hints, not labels.
- One column on phones; show errors next to the field, in words.

## Images and media

- `max-width: 100%; height: auto` on all media.
- `width` and `height` attributes on every `<img>` to reserve space (no layout jump).
- `loading="lazy"` on images below the first screen; never on the hero image.
- `srcset` and `sizes` so phones download small files; WebP or AVIF where possible.
- `aspect-ratio` for embeds (maps, video).

## Tables

- Wrap tables in a container with `overflow-x: auto`, or turn each row into a card on phones.
- Price lists and menus usually read better as lists than as tables on a phone.

## Viewport height and safe areas

- `100vh` is taller than the visible area on mobile browsers; use `min-height: 100dvh` with `100vh` as the fallback line before it.
- Fixed bottom bars need `padding-bottom: env(safe-area-inset-bottom)` for phones with a home indicator.

## Performance on mobile networks

- Compress images; the hero should be under ~200 KB.
- Load only the fonts and scripts the page uses; avoid animation libraries for a static page.
- Respect `prefers-reduced-motion`.

## What to check by eye

At 360px, 390px, 768px, 1024px and 1440px:
- no horizontal scroll;
- the main action is visible without scrolling far;
- text is readable without zoom and buttons are easy to tap;
- images are not cut in a way that hides the subject;
- nothing overlaps (fixed headers, chat widgets, cookie banners).
