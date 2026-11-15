# Aether Engine 0.51 (43) — development update

## Implemented in source

- Footer controls share one control row with a narrow-window fallback. Purchased status no longer adds a secondary line that shifts adjacent controls.
- Studio hides its empty secondary list, uses a full-width empty state and keeps the sidebar Import Wallpaper as the sole import button. Populated media list uses a clear plain background.
- Imports inspect media instead of limiting videos to MP4/MOV extensions. Native playback is preserved when a real frame decodes. Failed inputs try an AVFoundation MP4 playback copy, then an optional bundled signed AetherVideoConverter with FFmpeg-compatible arguments. Originals are preserved; output is validated before acceptance. Conversion is time-bounded. Unsupported, damaged or protected inputs produce explicit errors.
- Aether Monogram source matches the approved website asset; icon packaging also updates watermark/About icon automatically.
- Catalog cards show aggregate five-star ratings. Details allow rating and private reports. Local imports have no community controls.
- Optional usage statistics default off. Settings include deletion of community participation data. Local filenames, files and audio are not sent. Privacy manifest declares the new data categories.
- Website counterpart adds protected admin inventory, filters by author/category/type, ratings, report workflow, opted-in downloads and day-7 retention, and optional official daily Apple sales report retrieval. No fabricated historical data.

## Required before release

- macOS CI compile/tests and real-device UI checks at narrow/wide sizes, purchased/unpurchased states, empty/populated Studio, long titles, VoiceOver and Reduce Motion.
- Package and sign a reviewed extended decoder in Contents/MacOS/AetherVideoConverter; it is not present yet. Native conversion alone cannot decode every codec or container. Include appropriate decoder license/source/relink materials. Test H.264, HEVC hvc1/hev1, VP9/WebM, AV1, MKV, AVI, portrait/rotation, corrupt, protected, huge and cancelled media. No promise that every possible video works.
- Configure website D1 and Cloudflare Access, deploy its API, test authenticated/private data and anonymous public endpoints. Connect Apple sales credentials server-side if purchase reporting is desired.
- Change App Store privacy answers from Data Not Collected to match this release before submission. Confirm content-rights declaration with actual rights evidence. Do not infer permission from AI generation or a filename.
- Finish Monogram brand guide and all store/document/video collateral. Visually verify small icons and watermark backgrounds. Capture the missing tenth screenshot using the tested new app.
- Use manual App Store release while final acceptance is incomplete. Add the first non-consumable purchase to the same submission after testing.

This update is not a signed/uploaded build and has not been submitted to Apple. Do not merge into a public release until the release checks pass.
