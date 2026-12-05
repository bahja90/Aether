# Plan: a page where artists follow their own work

Status: **approved and built** (5 December 2026). The owner chose the email sign-in link and counting every download. Built in app 0.64.10 (74) and on Aether-Website `feature/0.64` (ADR 0003, migration `0006-artist-access.sql`); not deployed.

## Why

The owner asked how artists can see and track their work: what they submitted, what was published, downloads, ratings and more. He called it very important: artists who can see that people use their work keep submitting, and the library's size is Aether's biggest gap against competitors.

## What exists today

- **Email when a submission arrives** (`templates.received`), sent with Resend if `RESEND_API_KEY` is set.
- **Weekly numbers email**, sent by hand from Admin → Artists (at most once a week): per published wallpaper, downloads and "kept on a desktop for a day".
- **Admin → Artists**: the same numbers, for the owner only.
- **Not available to artists:** the status of a submission (in review, published, not accepted and why), ratings, numbers over time, and anything between the weekly emails.
- **Data limits:** downloads and keeps are only counted from installations that turned on "Share usage statistics", which is off by default. Ratings come from everyone who rates. Today's production database has 3 submissions from 2 artists, none published, 6 ratings and 2 counted downloads.

## Proposal: "Your Art" on aetherart.app/artist

### Signing in (no passwords, no accounts)

The artist types the email they submitted with and receives a one-time sign-in link (valid 15 minutes, used once). The page stays signed in for 30 days on that browser (secure, HTTP-only cookie). Requests are rate-limited per email and per network (the existing `rate_limits` table), and the page answers the same way whether or not the email has submissions, so it can't be used to find out who submitted.

Alternative (owner to choose): no sign-in email; instead every email Aether already sends an artist (received, published, weekly numbers) carries a private link to their page. Fewer emails, but anyone the artist forwards an email to can see the page.

### What the page shows

1. **Totals:** wallpapers published, downloads, people who kept one, average rating.
2. **Every submission**, newest first: picture, title, status (In review, Approved, Published, Not accepted with the reviewer's reason, Withdrawn), submitted and published dates. A pending submission can be withdrawn.
3. **Each published wallpaper:** downloads (all time and the last 30 days), people who kept it on their desktop for a day, average rating and number of ratings, and a 12-week chart of downloads.
4. **A plain note on the numbers:** downloads and keeps only include people who share anonymous usage, so the real numbers are higher; ratings include everyone who rated.
5. Links: Submit more art, the Scenes guide, contact.

The design follows the website's Aurora style (dark glass, violet, no blue).

### In the app

Help → "Your Art (for Artists)…" opens the page, next to Submit Your Art… (one new menu item, translated into all seven languages).

## Storage changes (new migration `0006-artist-access.sql`)

- `artist_links (token_hash TEXT PRIMARY KEY, email TEXT NOT NULL, expires_at TEXT NOT NULL, used_at TEXT)`: one-time sign-in links, stored only as SHA-256 hashes.
- `artist_sessions (token_hash TEXT PRIMARY KEY, email TEXT NOT NULL, created_at TEXT NOT NULL, expires_at TEXT NOT NULL)`: signed-in browsers, hashed; expired rows are deleted when a new session is made.
- Nothing else changes. Numbers come from the existing `submissions`, `events`, `keeps` and `ratings` tables.

## Optional, separate decision: count every download

To give artists realistic numbers, the app could report each finished download for everyone, carrying only the wallpaper's ID (no installation ID, nothing that identifies the Mac), and the server would add one to a per-wallpaper, per-day counter (`download_counts (wallpaper_id, day, count)`). This changes the privacy policy and the App Store privacy answers ("Usage Data, not linked to you"), and needs an app update (0.64.10). Without it, the page shows the opt-in numbers above.

## Cost and services

- No new Cloudflare service: the existing Pages Functions and D1 database. D1 and Functions use stays far inside the current free limits at today's numbers.
- Sign-in emails use the existing Resend key. Resend's free plan allows 3,000 emails a month and 100 a day; one email per sign-in stays far below that at today's numbers. Whether `RESEND_API_KEY` is set in production: UNVERIFIED (Admin → Artists shows it). Without it, sign-in links can't be sent, and the private-link alternative needs email too.
- No change to any plan, bill or payment.

## Release

Built on Aether-Website `feature/0.64`, tested with the existing test setup, and published on release day with migrations 0004, 0005 and 0006, after Apple approves 0.64 and with the owner's go.
