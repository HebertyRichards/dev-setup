# Ethics and publishing

A demo uses a real business's name and material without a contract yet. Done carelessly it can look like impersonation, mislead that business's customers, or expose data. These rules keep it a proposal.

## Contents
- Showing the demo
- Publishing a link
- Content honesty
- Data and privacy
- When the client says yes
- When the client says no

## Showing the demo

- Prefer screenshots (390px and 1280px) or a screen recording sent directly to the owner. Nothing goes online.
- If a link is needed, see "Publishing a link". Never send the demo to the business's customers.

## Publishing a link

- Use your own domain or subdomain: `demos.yourdomain.com.br/<slug>`. Never register a domain with the client's name before they hire you: it can block them later and looks like squatting.
- Protect the folder with a password (Hostinger's hPanel has a "Password Protect Directories" tool), or at least keep the `noindex` meta and `robots.txt`.
- Keep the demo banner. It must say the page is a demonstration and not the official site.
- Take the demo down when the proposal ends, whatever the answer.

## Content honesty

- Reviews: copy real public reviews with their source and mark the element `data-real`, or keep the "Exemplo" tag. An invented review presented as real is deceptive advertising (Brazilian Consumer Code, art. 37) and breaks the platforms' rules.
- Numbers, awards, years in business, certifications: only what the owner confirmed.
- Photos: the business's own, used to show them the demo. Stock photos only from licensed sources (e.g. Unsplash, Pexels) and only as placeholders. Never take photos from competitors.
- Regulated professions: follow `segments.md`.

## Data and privacy

- No contact forms and no analytics or ad pixels in a demo: they would collect visitors' data nobody agreed to (LGPD).
- The brief stays outside the published folder. `new_demo.py` does not copy it there.
- Never ask for or store the client's passwords (Instagram, Google, domain, hosting). If the project goes ahead, the client adds you as a manager or collaborator.

## When the client says yes

Turn the demo into the real site:

1. Remove the demo banner, the `noindex` meta and the `robots.txt` Disallow.
2. Replace every placeholder photo and every "Exemplo" review with real ones.
3. Put it on the client's domain, in the client's name (they own the domain and the hosting account, or there is a written agreement saying who owns what).
4. Add analytics only now, with a privacy notice.
5. Run `mobile_first_checker.py` and, for PHP back-ends, `php-hostinger-security`.

## When the client says no

Delete the published demo and the photos you collected from them. Keep only the template structure.
