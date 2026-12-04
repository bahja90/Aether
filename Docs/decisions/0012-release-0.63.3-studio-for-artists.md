# 0012: Studio for artists, sound visualiser and calendar line (0.63.3)

Status: Accepted (owner's "go" for stage 2 of 0.63, 4 December 2026)

## Context

Stage 2 of 0.63 (see ADR 0011) covers the roadmap's Studio 2 and live elements: painting where effects show, sliders artists choose, preview clips, a calendar line in the clock and a music visualiser. Scenes never contain code (ADR 0009), so every new capability is data that Aether's own renderer interprets.

## Decision

- **Masks:** `SceneLayer.mask` is a `SceneMask`, a 32 × 18 grid of bytes (255 shows the effect). The renderer uploads the active layers' masks into a 4-slice `r8Unorm` texture array and multiplies each layer's strength by its slice, sampled in picture coordinates so a mask stays on the picture whatever the crop. Wrong-sized masks are treated as "everywhere".
- **Artist sliders:** `SceneLayer.artistControl` names one setting (Strength or Speed) of that layer. It rides in the layer, so it travels in `.aetherscene` files and catalog `scene.layers` without a new format. Labels are shown through `safeLabel` (one line, 32 characters).
- **Visualiser:** `SceneLayerKind.visualiser` (shader slot 16). `AudioBands` uses eight Goertzel filters (60 Hz–11 kHz) on the existing opt-in microphone tap; only eight numbers reach the renderer (uniforms 11 and 12).
- **Preview clips:** `.aetherscene` gains an optional file with role `clip` (MP4/MOV/M4V, ≤ 40 MB). Stills are rendered offscreen by the same renderer (`renderOffscreen`) and encoded with AVAssetWriter; videos use their first 6 seconds. Older app versions reject the unknown role; Scenes are not yet public, so this is accepted.
- **Calendar line:** `ClockSettings.showsNextEvent` (off by default). `NextEventProvider` reads today's and tomorrow's events with EventKit after the person turns it on and allows full access; only start time and title reach the clock, through `CalendarLineBus`. New entitlement `com.apple.security.personal-information.calendars` and usage strings.
- **Storage (additive):** new optional fields `mask`, `artistControl`, `showsNextEvent`; older files decode unchanged. No database change. The website change (draft PR #15) keeps these fields after cleaning and needs no new table.
- **Not built:** focus-point marking on the website and admin (needs a new database column, so a written storage plan first).

## Consequences

- Artists can make Scenes that look designed, not just layered, and reviewers see them move on the admin card.
- The App Store build asks for calendar access only when the person turns the line on. App Privacy answers stay the same because nothing is collected (to confirm before submission).
