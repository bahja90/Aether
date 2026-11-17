# Context audit — 17 November 2026

Baseline: main commit `6ce9cad73c08f1bb632c167b8e794c54715945bf`. Reviewed the complete tracked text-file inventory: app/models/services/views/resources, tests, Xcode/SwiftPM configuration, packaging scripts, workflows, content metadata and existing documentation; sampled recent commit history to distinguish historical notes from current code. Binary branding was inventoried; its visual accuracy was not independently audited. This is not an exhaustive security or historical secret audit. No app behavior, catalog object, workflow or Apple state is changed by this documentation work.

## Discrepancies and missing facts

| Evidence | Difference / treatment |
| --- | --- |
| README project workflow | Former default to merge tested changes conflicts with the requested plan/review-first rules; replaced with pointer to AGENTS.md |
| `Packaging/R2_CATALOG.md` | Historical 0.46 description says 17 items, plaintext CatalogMedia and 0.46 upload; current bootstrap has 49 entries, protected vault/session, and 0.53 (45) metadata |
| `RELEASE_CHECKLIST.md` | Says exactly five concept previews; current macOS packaging asserts zero concept PNGs and uses remote catalog metadata |
| `Packaging/PACK_FORMAT.md` | Its 0.42 statement of no production catalog predates the R2 catalog; pack import and current catalog are distinct mechanisms |
| `Docs/Development-Pipeline.md` | Historical 0.50 email-report description predates direct CommunityStore reports; code posts `/api/reports` |
| `VERSIONING.md` | Says SwiftPM artifacts retain workflow-run build identifier; current workflow reads build from Packaging/Info.plist (45), shared with Xcode metadata |
| `RELEASE_CHECKLIST.md` branding wording | Early gate says implementation not claimed; later gate and current branding doc indicate Monogram source integrated, with physical/collateral review still pending |
| Owner reports Apple submission completed | Repository README/release notes still call declaration/submission unresolved; actual App Store Connect state is **UNVERIFIED** from this checkout; do not undo or infer it |
| Blank project-facts template | Platform/build/services inferred only where supported by code. User audience inferred from product behavior, not independently validated research |
| Separate website/backend | Client and docs mention API/D1/Access; no backend source, schema, admin authorization or deployment config here. Those details remain **UNVERIFIED** |

Historical documents are retained as evidence rather than silently rewritten. Use architecture/modules for current implementation and historical notes for their named versions. Live R2 objects can differ from the checked-in copies; no live catalog comparison was performed for this task.

## Security observations

- No obvious private-key, GitHub-token, AWS access-key or hardcoded secret-assignment patterns were found in the reviewed current text snapshot. This limited scan does not certify commit history or external stores.
- Catalog byte integrity is bound to SHA-256/size and a pinned HTTPS host. The manifest is not independently signed; a compromised publishing origin can change both bytes and hashes.
- R2 originals are public. AES-GCM protects local cached bytes but does not prevent URL sharing, playback-copy access by the user or screen capture.
- Community mutations identify the client through `X-Aether-Client`, a UUID in preferences, not an authenticated Aether account. Server ownership checks, abuse protection and deletion scope cannot be established without backend source/testing.
- Pack URL checks reject localhost, `.local` and explicit loopback values, but do not implement a complete private-address/DNS policy. Treat untrusted manifests as a review area; checksum/license fields do not authenticate the publisher.
- UpdateService decodes a configured feed and compares versions; the current implementation does not verify a signature/hash, minimum OS or build order before presenting an update. No feed is configured and no installer is implemented. Re-review before enabling it.
- Diagnostics include user-chosen titles and display names. Export is a user action; review/redact sensitive names before sharing. Do not add automatic uploads without approved privacy changes.
- App Store sandbox and ad-hoc direct packaging have different entitlements. Passing direct-build tests does not establish sandbox/Keychain/StoreKit acceptance.

## Validation for this PR

Documentation-only validation checks relative links, source references, case-safe paths, required sections and allowed file scope. Existing 93 XCTest methods were inventoried, not executed here; macOS frameworks are unavailable on this Linux host. No CI, deployment, release, Apple upload or submission was requested. The head commit uses `[skip ci]` because `community-validation.yml` otherwise triggers for every pull request.
