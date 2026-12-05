# Plan: Focus point on upload

Status: **proposed, waiting for the owner's approval** (written 5 December 2026 for 0.64).
Nothing in this plan is built. AGENTS.md rule 4 requires an approved written plan before data
storage changes, and this one adds a column to the website's database.

## Why

Wide (ultrawide) and tall (portrait) displays crop a 16:9 picture. Since 0.63 the app keeps an
artwork's subject in view when the catalog entry has a `focusPoint` (`Wallpaper.focusPoint`,
0…1 from the top-left), but nobody can set it yet: the submit page and the Observatory have no
way to mark it, so every Community wallpaper is cropped around its centre.

## What changes

**Submit page (`submit.html`, `submit.js`).** After the preview loads, a step "Mark the
subject" shows the picture with a dot the artist can drag (keyboard: arrow keys move it, Enter
sets it). Skipping it keeps the centre. For videos the first frame is used.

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

**Aether's own wallpapers.** The owner can mark a focus point for existing catalog wallpapers in
the Observatory's Library view; it is saved in the catalog entry when the catalog is next
published (publishing stays the owner's step).

## Privacy and App Store

Nothing about people is stored: two numbers per artwork. No privacy-policy change.

## Rollout

1. Owner approves this plan.
2. Website: migration `0005-focus-point.sql`, the submit step, the review-card dot and the
   catalog key, in one pull request; deployed only with the owner's go-ahead, after the
   migration is applied to the production database.
3. Remove anything here that the owner changes, so this file stays true.
