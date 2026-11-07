# 0.42 expanded batch

Status: published as 0.42 (21), Actions run 42407281605. All 51 tests and startup probes passed; 80 captures generated. CI window-height constraints and a Dark-theme contrast concern mean visual acceptance remains incomplete. See RELEASE_STATUS.md for evidence. Not a production release.

| Priority | Work item | Implemented scope / remaining gate |
| --- | --- | --- |
| P0 | Responsive layout | Separate playback region; pinned Studio footer; compact details sheets; point-based thresholds. Physical scaling/portrait checks pending. |
| P0 | Native visual review | Release workflow captures 80 Light/Dark PNGs across 820×560, 1024×640, 1440×900 and 1920×1080 point windows; top/bottom in five routes. Capture execution and human review pending. |
| P0 | Trusted installation | Developer ID/notarization helper, usage description and audio-input entitlement prepared. Owner certificate/keychain profile and clean-Mac verification required. No production signing performed. |
| P1 | History / restore | Last 50 distinct prior assignments; restore display, rate, Fill/Fit and crop; missing media/displays disabled; clear confirmation. Does not snapshot older revisions of scene/media files. |
| P1 | Storage manager | Largest-first imported-media list, thumbnails, multi-select, sizes, active indicators, Finder reveal and confirmed recoverable Trash deletion. Originals outside Aether are protected. |
| P1 | Loop inspection | Unsaved draft playback and end→start frame comparison. Does not synthesize a seamless loop or missing frames. |
| P1 | Transitions | Optional 0.35-second image/scene crossfades with Reduce Motion and suspension protection. Videos deliberately cut directly; video crossfading deferred pending decoder-budget testing. |
| P1 | Diagnostics | On-screen 2-second process CPU/resident-memory samples plus playback state. Does not claim GPU/decoder-process memory attribution. |
| P1 | Polish / reliability | Multi-import/drop, progress, save/recovery errors, corrupt-state backup, thumbnail cache, gallery actions, onboarding and guide. |
| P1 | Anime | Separate navigation/category, persistence, import classification and Static/Animated filtering. No licensed franchise artwork implied. |
| P2 | Audio reactivity | Explicit opt-in microphone loudness for scene layers; off on launch/suspension/quit. No recording/upload; not system-audio capture. Hardware/privacy/native testing pending. |
| P2 | Scene editor | Up to four ordered procedural Fog/Ember/Breathing Light layers, enabled state, intensity, speed and audio modulation; persistent preview and Apply. Experimental, not an arbitrary-image/depth-map/3D editor. |
| P2 | Wallpaper packs | Reviewed publisher JSON, license metadata, bounded HTTPS downloads, SHA-256 and size checks, inspected local imports. Hosted/verified curated catalog and rights-cleared production assets remain external dependencies. |

## Validation rules

- Local Swift grammar parsing is not Swift compilation or Apple SDK type checking.
- macOS Swift tests, packaged launch probes and native captures run in the **one next approved release workflow**, not separate unapproved builds.
- Native screenshots must be reviewed; image existence is not an automatic clipping detector.
- Physical Mac checks still cover macOS scaling, portrait/ultrawide monitors, Mission Control/Spaces, power, audio hardware changes and accessibility.
- This is not yet a signed, licensed-content-complete 1.0 release.
