# Plan: Popular, by who keeps a wallpaper

Status: **approved by the owner on 5 December 2026** (written 4 December 2026). Built in Aether 0.64.1 (65)
and on Aether-Website branch `feature/0.64`; not deployed yet. AGENTS.md rule 4 requires an approved
written plan before data storage changes, and this one adds a table to the website's database.

## Why

Today the Popular order counts star ratings. Few people rate, and ratings can be gamed. The
number of people who apply a wallpaper and **keep it for at least a day** is a stronger signal
and needs no extra effort from anyone. Wallpaper Animator ranks its gallery the same way.

## What is counted

- One "kept" record per installation per catalog wallpaper, at most once ever.
- A wallpaper counts as kept when it has been the wallpaper on any display for 24 hours in total
  (time with the Mac asleep doesn't count; the 24 hours don't need to be in one go).
- Only catalog wallpapers (with a `remoteAsset`). Your own imports are never reported.
- Only when **Share anonymous usage** (the existing optional setting) is on. Off by default
  stays off; nothing is sent otherwise.

## What is sent and stored

- The app sends `POST /api/keeps` with `{ "wallpaperID": "<catalog UUID>" }` and the existing
  random installation ID header (`X-Aether-Client`), the same way ratings work. No account,
  no name, no device details, no time of use beyond the day.
- New table, added by migration `0004-keeps.sql` (additive; no existing table changes):

  ```sql
  CREATE TABLE IF NOT EXISTS keeps (
    client_id    TEXT NOT NULL REFERENCES clients(id),
    wallpaper_id TEXT NOT NULL,
    day          TEXT NOT NULL,
    PRIMARY KEY (client_id, wallpaper_id)
  );
  CREATE INDEX IF NOT EXISTS keeps_wallpaper ON keeps(wallpaper_id);
  ```
- `GET /api/ratings` gains a `keeps` count per wallpaper next to the rating average and count.
- "Delete my participation" also deletes the installation's `keeps` rows (added to the existing
  delete list), so the current privacy promise still holds.
- Rate limit: the existing per-client limiter; at most one `keeps` row per wallpaper per client
  by the primary key.

## How the app uses it

- `LibrarySort.popular` orders by keeps first, then rating count, then newest. With no keeps
  data yet (offline, or before enough people share usage), it falls back to today's order.
- The app keeps a small local tally of seconds shown per catalog wallpaper (UserDefaults,
  wallpaper IDs only) and clears each entry once it has been reported.

## Privacy and App Store

- The privacy policy's "Optional usage" section adds one line: "whether you kept a catalog
  wallpaper for a day".
- App Store Connect → App Privacy: the existing "Product Interaction, not linked to you,
  not used for tracking" entry already covers this; no new category.

## Rollout

1. Owner approves this plan.
2. Website: migration `0004-keeps.sql`, the `keeps` route, the delete-list change and the
   privacy-policy line, in one pull request; published only with the owner's go-ahead.
3. App: the local tally (`KeepTally`), the report and the new Popular order, in 0.64.1 on `feature/0.64`.
4. Remove anything here that the owner changes, so this file stays true.
