# 0.53 (45) app regression review

Scope: app only. Website deployment, Apple submission and purchase reporting configuration are excluded.

## Confirmed issues addressed

- Redundant centre toolbar symbol and duplicate Settings action removed. Native section title remains; footer Settings and the macOS Settings command remain.
- Sort menu items are direct actions rather than a nested Picker submenu.
- New and existing playlist intervals use a number field with Minutes/Hours/Days. Existing stored minute durations remain the source of truth. Invalid drafts keep the last valid duration; creation is disabled until corrected. Supported duration: one minute to 365 days.
- Overflow from extreme stored interval integers is prevented by normalizing bounds and converting to TimeInterval before multiplication.
- Toggling Shuffle no longer postpones the active rotation countdown. A changed interval still reschedules it.
- Duplicate/colliding IDs in a decodable saved library are treated as corrupt state: exact original bytes are backed up before recovery, avoiding unique-key dictionary traps and preserving original imported files.
- Playlist row controls have a narrow-window stacked layout.

## Automated verification

The PR validation runs the complete Swift test suite, release-metadata verification, an Xcode Release build, and native layout captures. The separate playback workflow also runs the complete test suite and an unsigned App Store archive. The merged build additionally compiles arm64 release binaries, verifies bundle architecture/resources/signature, runs packaged-app responsiveness probes, and packages the app plus matching Git-archived Xcode source.

Existing tests cover playback initialization/failed-apply preservation, original-frame/rate behaviour, import preflight and broken media, catalog integrity/reconciliation, personal file protection, protected-cache cryptography, library persistence/recovery, window/display layout, settings, watermark policy and automation models. New tests cover unit conversion, invalid/overflow values, timer persistence, Shuffle countdown preservation and duplicate-ID recovery.

Native captures include four window sizes in Light/Dark, toolbar and short/inline details, and the new playlist/rotation-unit controls. Successful image generation is followed by visual review; it is not treated as proof of every display configuration. Exact test counts and outcomes are recorded in the associated GitHub Actions runs and PR.

## Physical-device acceptance still required

Real MacBook/external-display playback, scaled modes, Spaces/Mission Control/Stage Manager, sleep/wake, power transitions, keyboard/VoiceOver, real StoreKit purchase/restore and extended codec testing remain on the release checklist. The extended decoder is still not bundled. This review does not claim universal format support or the absence of all possible bugs.
