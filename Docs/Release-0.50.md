# Aether Engine 0.50 (42)

Adds the approved library and automation improvements: New Arrivals and viewed badges, favorites rotation, day/night playlist collections, durable monitor identities, report review/email drafts, support-purchase disclosure and a visible restore control. Adds tags to all 49 published wallpapers and preserves catalog metadata as read-only while local imports remain editable.

Catalog handling validates replacement manifests before changing the saved library. Existing offline cache and Reduce Motion support remain, with keyboard gallery activation and additional accessible labels. Onboarding now explains the first download/apply flow and optional support purchase.

## Validation

- Swift syntax parsed locally; macOS automated tests and unsigned App Store archive passed for commit `6a4d1128c462e40c777c35315084fa73113e3b6e`. Follow-up crop/history corrections require their own final build check.
- Release metadata increased together from 0.49 (41) to 0.50 (42).
- Tagged catalog preserves all 49 live IDs, media URLs, hashes, byte sizes and dimensions (45 still, 4 animated).
- Added regression tests for rejected updates preserving cache bytes, offline viewed-state persistence, legacy tag fallback bound to asset hash, local metadata edits and ID collision rejection, favorites changes, and legacy automation decoding.
- Physical-device accessibility, playback, display reconnect, StoreKit and signed-upload checks remain required. GitHub build status must be checked before distribution.

No R2 objects or App Store release submissions were modified by this source update.
