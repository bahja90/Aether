# Plan: Focus point on upload

Status: **approved by the owner on 5 December 2026 ("go for it") and built** on Aether-Website
`feature/0.64` (website only; the app already reads the key). Not deployed, and migration 0005 is
not applied. AGENTS.md rule 4 requires an approved written plan before data storage changes, and
this one adds two columns to the website's database.

## Why

Wide (ultrawide) and tall (portrait) displays crop a 16:9 picture. Since 0.63 the app keeps an
artwork's subject in view when the catalog entry has a `focusPoint` (`Wallpaper.focusPoint`,
0…1 from the top-left), but nobody can set it yet: the submit page and the Observatory have no
way to mark it, so every Community wallpaper is cropped around its centre.

## What changes

**Submit page (`submit.html`, `submit.js`).** After the preview loads, a step "Mark the
subject" shows the picture with a dot the artist can click or drag (keyboard: arrow keys move it,
Shift moves further, Home resets), plus how it would look on a 21:9 and a 9:16 screen. Skipping it
keeps the centre. For videos the preview frame (from the first seconds) is used. The picker is one
shared file, `focus-picker.js`, used by the submit page and the Observatory.

**Observatory review card.** The reviewer sees the dot on the preview, plus how the picture
would look on a 21:9 and a 9:16 screen, and can move the dot before approving.

**Storage (website database, additive).** Migration `0005-focus-point.sql`:

```sql
ALTER TABLE submissions ADD COLUMN focus_x REAL;   -- 0…1 from the left, NULL = not marked
ALTER TABLE submissions ADD COLUMN focus_y REAL;   -- 0…1 from the top,  NULL = not marked
```

No existing column changes; existing rows stay NULL (centre). Values outside 0…1 or not finite
are refused by the server.

**Catalog.** When a submission is published, `catalogEntry` writes
`"focusPoint": {"x": 0.42, "y": 0.31}` only when both values are set. The app already reads this
optional key (0.63+); older app versions ignore unknown keys, so no app change is needed.

**Aether's own wallpapers.** The owner can mark or clear a focus point for any wallpaper already in
the catalog from the Observatory's Library view (button on each tile). Changed while building:
pressing Save writes that one entry into `catalog.json` at once, after backing up the previous
catalog, instead of waiting for the next publish (a publish only runs when a submission is
approved, so it could have waited indefinitely). Only the owner, signed in, can do this.

**Safety.** The app decodes the whole catalog at once, so a malformed `focusPoint` would hide every
wallpaper. The server only writes two numbers from 0 to 1 (rounded to 3 decimals) and the catalog
check (`validateEntry`) refuses any other shape.

## Privacy and App Store

Nothing about people is stored: two numbers per artwork. No privacy-policy change.

## Cost

No new Cloudflare service or setting. Two numbers per submission in D1. Each Library save writes the
catalog and one backup copy of it to R2 (a small JSON file), like publishing already does.

## Rollout

1. Owner approves this plan. Done, 5 December 2026.
2. Website: migration `0005-focus-point.sql`, the submit step, the review-card dot and the
   catalog key, in one pull request; deployed only with the owner's go-ahead, after the
   migration is applied to the production database.
3. Remove anything here that the owner changes, so this file stays true.
