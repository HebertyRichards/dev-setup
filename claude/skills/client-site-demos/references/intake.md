# Intake: what to collect before building

Ask one question at a time and accept "don't know". Most answers are already public on the business's Instagram, Google Business profile or WhatsApp Business catalogue.

## Contents
- Questions
- Brief fields
- Where to find the material
- What not to collect

## Questions

1. **Business:** name exactly as on the storefront, segment, city and neighbourhood.
2. **Main action:** what should a visitor do first - message on WhatsApp, call, book online, order? One action only.
3. **Offer:** the 3 to 8 services or products people ask for most, with price or "from R$ X". Prices are the most persuasive detail on a small-business page.
4. **Proof:** how long they have existed, who serves the customer, public reviews (Google, iFood, Instagram comments).
5. **Place:** full address, opening hours, parking, delivery area or service area.
6. **Look:** logo, colours on the storefront and packaging, 3 to 6 photos of the place, products or team.
7. **Voice:** how they talk to customers - formal, relaxed, regional. Copy a caption or a WhatsApp greeting they wrote.

## Brief fields

`python scripts/new_demo.py --example brief.json` writes a filled example.

| Field | Required | Notes |
|---|---|---|
| `business_name` | yes | as on the storefront |
| `segment` | yes | free text, e.g. `barbershop`, `bakery`, `dental clinic` |
| `language` | no | `pt-BR` (default) or `en` |
| `city` | yes | "Campinas - SP" |
| `address` | no | used in the hero, the location section and the map link |
| `tagline` | no | one specific sentence; left empty it becomes a TODO |
| `main_action` | yes | `whatsapp`, `call`, `book` or `order` |
| `whatsapp` / `phone` | for whatsapp/call | any format; must include country code 55 and area code |
| `action_url` | for book/order | `https://` booking or ordering link |
| `hours` | no | left empty it becomes a TODO |
| `instagram` | no | handle, with or without @ |
| `primary_color` | yes | `#RRGGBB`; text colour on it is chosen by contrast |
| `accent_color` | no | `#RRGGBB`; used only for borders and focus, never for text |
| `services` | yes | list of `{"name", "price", "description"}`; only `name` is required |

## Where to find the material

- **Google Business profile:** hours, address, phone, photos, reviews.
- **Instagram:** colours, photos, prices in highlights or captions, the owner's way of writing.
- **WhatsApp Business:** catalogue with products and prices, greeting message.
- **Storefront:** a photo of the facade shows the real name, colours and logo.

Public material can be used to **show the demo to that business**. Publishing it anywhere else needs the owner's permission (see `ethics-and-publishing.md`).

## What not to collect

- Personal data of the owner's customers (names, phones, health or legal details).
- Passwords to the client's Instagram, Google or domain accounts. If the project goes ahead, the client adds the developer as a manager; they never share the password.
- Anything the owner asked to keep private (supplier prices, margins).
