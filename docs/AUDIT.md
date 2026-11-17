# Documentation audit — 17 November 2026
Base: main 6ce9cad73c08f1bb632c167b8e794c54715945bf. Repository text, tree, workflow definitions, tests and recent commit messages were reviewed. No native test, external backend inspection, production-state certification or full-history secret scan was performed.

| Discrepancy / uncertainty | Evidence and action |
| --- | --- |
| Older upload instructions say 0.47/build 39 | VERSION and current README say 0.53/build 45. Follow version files and reconcile Packaging/APP_STORE_UPLOAD.md before an upload. |
| Checklist says exactly five concept previews | macos-build requires zero concept images. Reconcile RELEASE_CHECKLIST.md before treating build gate as executable truth. |
| Older report guide describes email/copy only | Docs/Development-Pipeline.md is a 0.50 historical snapshot; CommunityStore now sends private reports to an API. Use current code/module guide. |
| Rights/branding/backend readiness not closed in repo | README, rights workflow and RELEASE_CHECKLIST retain unresolved gates. Owner statements/submission history do not independently verify deployment or legal clearance. |
| Website/admin/backend source absent | Production Access/D1 setup, authentication, metrics correctness and retention are UNVERIFIED by this audit. |
| Catalog snapshots versus live source | GitHub changes alone do not update R2. Do not claim publication from a source commit. |
| Unlimited video support requested historically | Current code/docs say optional extended decoder is unbundled. No universal support claim. |

## Security observations
No credential material was identified by a limited current-text pattern scan; this is not a guarantee or a history scan. Do not copy private provenance/user data into new docs. Cache encryption uses CryptoKit AES-GCM and a device-only Keychain key; public R2 URLs remain public and plaintext playback files exist during a session. Community UUID header is not authentication; backend abuse/authorization/deletion protections require separate review. UpdateService decodes a feed but does not enforce HTTPS or a response size bound in its own implementation; production configuration and hardening need review before enabling a feed. No code was changed.

## Coverage gaps
See [testing matrix](TESTING.md): StoreKit transactions, live community API security/deletion/retention, clean reinstall/new-device behavior, physical displays/accessibility and production signing remain manual or UNVERIFIED. Automated fixture/model tests are narrower than release acceptance.
