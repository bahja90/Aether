# Moving Aether to a new Apple Developer account

Aether left its first developer account on 21 December 2026. Nothing was ever released there. The owner registers his own account; this is the order of work from then on. Store texts, review notes and App Privacy answers are in the owner's submission pack, not in this repository.

Since 24 December 2026 the Xcode project names no team at all, at the owner's request: nothing here may use the first account. Unsigned builds, tests and preflight work as before. An archive needs step 3 first.

## What can't move

| What | Why | What happens instead |
| --- | --- | --- |
| Bundle ID `com.bahja90.aether` | Apple keeps a bundle ID with the first account that uploaded a build, also after the app was removed ([Remove an app](https://developer.apple.com/help/app-store-connect/create-an-app-record/remove-an-app)) | A new bundle ID, set with `Packaging/app-identity.py` |
| The app record (6832689357), its TestFlight builds and testers | A transfer needs a version that was released | A new app record; testers are invited again |
| The in-app purchase | It belongs to the old app record | The same product under the new ID. No one ever bought the old one outside the sandbox |
| Data of the old app on a test Mac | The sandbox folder, app group, iCloud keys and keychain belong to the bundle ID and team | Settings → Backup & Sync → Back Up Settings… in the old app, then Restore in the new one. Downloads are downloaded again; imports have to be imported again |

## Steps when the account is active

1. **Owner:** accept the agreements in App Store Connect, the Paid Apps Agreement with bank and tax details too (the purchase doesn't load without it), and complete the EU trader status.
2. Read the team ID under Membership details. The bundle ID is the owner's choice and can't be changed after the first upload; `app.aetherart.engine` is proposed.
3. On a branch from `develop`: `python3 Packaging/app-identity.py --team <TEAM> --bundle-id <ID>`, then `python3 Packaging/release-version.py --next` with the usual notes.
4. On the Mac: `bash Packaging/preflight.sh`. Sign in to the new account in Xcode → Settings → Accounts.
5. In App Store Connect: new macOS app with that bundle ID, then the non-consumable purchase `<ID>.removeWatermark`.
6. **Website, before the first test purchase:** the Cloudflare Pages variables `APP_BUNDLE_ID` and `APP_PRODUCT_ID`, then a new deployment. Until then the server refuses every purchase of the new app.
7. App Store Server Notifications (version 2, production and sandbox): `https://aetherart.app/api/apple/notifications`.
8. Archive, upload, install through TestFlight (internal testing only), and run the purchase rows of [QA_CHECKLIST.md](../QA_CHECKLIST.md): P1 to P3, S3, S7 to S9, then U1.
9. Continue with [SHIP_CHECKLIST.md](SHIP_CHECKLIST.md).

Remove the old app from the test Mac before installing the new one: they are different apps to macOS, and both would draw wallpapers.
