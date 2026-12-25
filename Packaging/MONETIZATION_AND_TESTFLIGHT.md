# Aether Engine: free app + Remove Watermark

## Product and behavior

The app is free. Every bundled catalog and newly downloaded wallpaper-pack item can be applied without payment, with a small noninteractive Aether Engine watermark. A single non-consumable purchase removes the watermark from all current/future catalog wallpaper playback and catalog poster exports. Personal imports remain watermark-free.

Product ID (case-sensitive): `com.bahja90.aether.removeWatermark`
Product type: **Non-Consumable**
Reference name: **Aether Engine Support This Art**
English display name: **Support This Art**
English description: **Removes the Aether watermark for good.**
Target US base price: **USD 4.99**, one time. The app displays StoreKit's localized price.

The implementation uses StoreKit 2 verified current entitlements and transaction updates. It handles pending/cancelled purchases, verification failures, refunds/revocations, explicit Restore Purchases, and product-unavailable states. The entitlement is not granted by a UserDefaults Boolean. No app account or subscription is needed.

Since 0.66 the public file of a catalog wallpaper has the watermark inside the picture and the app draws its own on top; the original comes from Aether's server after it checked the purchase (ADR 0017). Personal files are never modified. Exported poster frames receive a watermarked copy while locked. This is not DRM or a protected raw-download system: local media remain accessible, and previously exported files are not rewritten after a purchase. Existing imported files without provenance remain classified as personal for compatibility; newly downloaded packs persist their origin.

## 1. Update your Mac's project

The original Mac copy came from a ZIP and cannot use git pull unless you subsequently cloned the repository.

1. Download the latest main branch ZIP from GitHub and extract it into a new folder.
2. Open **AetherEngine.xcodeproj**, not Package.swift.
3. Select target **AetherEngine > Signing & Capabilities**.
4. Check the team (set for both targets with `Packaging/app-identity.py`, see [Docs/NEW_ACCOUNT.md](../Docs/NEW_ACCOUNT.md)). Keep automatic signing enabled.
5. Confirm **Bundle ID com.bahja90.aether**, the **Version** in `VERSION` and the **Build** in `CURRENT_PROJECT_VERSION`. Increase the build number if it has already been uploaded.
6. Run the app. **Settings > General > Support This Art** contains the purchase and Restore Purchases.
7. Once product setup below is complete, choose **Product > Archive > Distribute App > App Store Connect > Upload**.

If you use a cloned working copy, pull main after preserving your local changes and re-check your signing team. Do not overwrite local signing edits blindly.

## 2. Configure App Store Connect

1. The account holder must have an active **Paid Apps Agreement** with required tax/banking information completed. Complete any legal/financial setup personally in App Store Connect.
2. Under **Pricing and Availability**, set the app download price to **Free**.
3. Open **In-App Purchases > +** and create a **Non-Consumable**.
4. Enter the exact Product ID and reference name above. Do not reuse a different ID from another app.
5. Set US base price **USD 4.99** and review availability and localized prices.
6. Add English display name/description above. Add other localizations as desired.
7. Supply the required review screenshot from the app's **Settings > General > Support This Art** screen and the review notes below.
8. Complete all required product metadata. Check the product is available in the sandbox; availability changes may take time to propagate.
9. For the first production In-App Purchase, attach the product to the app version's review submission. TestFlight distribution does not publish the app or start charging real customers.

The repository does not create or activate the real App Store Connect product or agreements.

### Review notes for 0.66 (paste into App Store Connect, adjust the build number)

> Aether Engine shows wallpapers on the Mac desktop. No account or login is needed.
>
> **Free use:** every wallpaper in the gallery can be downloaded and used for free, at full resolution. The free file has a visible "Aether Engine" watermark in its lower left corner.
>
> **In-app purchase "Support This Art"** (`com.bahja90.aether.removeWatermark`, non-consumable): Settings → General → Support This Art, or the button at the bottom of the sidebar. It removes the watermark. To do this the app downloads the original of each wallpaper from our own server, aetherart.app. The app sends the signed StoreKit transaction to that server, which verifies Apple's signature, the bundle ID and the product, and then allows the download for one hour. Sandbox purchases are accepted, so this works during review. It needs an internet connection; until the original has arrived the wallpaper keeps its watermark.
>
> **To see it:** download any wallpaper in Discover, choose Apply, buy Support This Art, and the wallpaper changes to the version without the watermark within a few seconds. Restore Purchases is in Settings.
>
> **What is sent:** only for supporters, the signed transaction. It contains no name, email address or payment details. Our server stores a hash of the purchase number, a daily download count and refunds. This is stated in the app (Settings → About → Privacy, and next to the purchase button) and in our privacy policy.

### Added in 0.67 (paste after the notes above)

> **Sound for Effects** (Settings → Playback → Sound for Effects, off by default): lets wallpaper effects move with music. Source "Sound on This Mac" uses a Core Audio process tap (macOS 14.2 or later) and asks for macOS's System Audio Recording permission; source "Microphone" asks for the microphone. The app turns the sound into a loudness and eight levels in memory. It never records, saves or sends sound, and it listens only while a wallpaper with a sound effect is playing. To see it: add Sound Visualizer to a wallpaper in its Effects tab, turn the setting on and play music.
>
> **Water rings** (Effects tab): a click on the empty desktop draws rings on the wallpaper. The app uses the position of the click and of windows, never their titles or contents.
>
> **Colors** (Effects tab): looks and sliders for each wallpaper. The free watermark stays.
>
> **Rules for Apps and Saved Setups** (Playlists page): while an app the person picks is open or in front, the wallpaper pauses or changes. The app compares the names of running apps with those rules on the Mac; nothing is stored or sent.

App Privacy answers for 0.67: nothing new, because sound, clicks and app names never leave the Mac.

App Privacy answers for 0.66: add **Purchases → Purchase History**, used for App Functionality, linked to the user, not used for tracking. In App Information, set the App Store Server Notifications URL (version 2, production and sandbox) to `https://aetherart.app/api/apple/notifications`, so refunds reach the server.

## 3. Test through TestFlight

1. Upload the signed archive for the current version/build and wait for Apple processing.
2. Open **TestFlight > macOS**, select the new build, and complete any export-compliance questions based on this build's actual implementation.
3. Add the build to your internal testing group, then explicitly select the team members who should receive invitations. Install Apple's TestFlight app on the Mac and accept the invitation.
4. Install the new build from TestFlight; an old build will not gain these features automatically.
5. TestFlight purchases use Apple's sandbox and do not incur real charges. A test purchase does not grant a production entitlement when the app later ships.
6. For external testers, complete Test Information, What to Test, beta-review contact details and beta-review requirements before invitations/public testing.

### Required acceptance checks

- Without purchase: apply bundled static image, imported personal image/video, and downloaded pack. Only catalog/pack media are watermarked.
- Apply catalog wallpapers on two monitors. Purchase once: both overlays disappear without restarting playback.
- Confirm Apple's confirmation sheet describes a one-time purchase and shows the expected storefront price.
- Cancel the purchase: retain the watermark and keep the app usable.
- Test pending approval, denied/failed and unverified transactions with Xcode StoreKit testing: no premature unlock.
- Relaunch and reinstall the sandbox app: verified entitlement restores access; Restore Purchases reports whether a purchase exists.
- Refund/revoke a test purchase using StoreKit testing: catalog watermark returns.
- Lose network access: wallpaper playback continues; unavailable product disables buying and offers retry. Existing verified StoreKit entitlements should remain available from Apple's local transaction history.
- Export catalog video poster before/after purchase: only the free poster copy is marked. Source file stays unchanged.
- Check wallpaper visibility, click-through, Dock placement, Spaces, sleep/wake and display reconnection.

For local transaction simulation, create a StoreKit Configuration File in Xcode with the same Non-Consumable ID, set the price to 4.99, and select it in **Edit Scheme > Run > Options > StoreKit Configuration**. Remove that local configuration for real sandbox product-configuration verification. StoreKit configuration is not a substitute for App Store Connect setup.

## Verification limits

CI compiles/tests models, persisted wallpaper origin, personal/pack import behavior and watermarked poster generation, and validates an unsigned Xcode archive. Live purchase, cancellation, restore, pending and refund flows must still be exercised using Xcode StoreKit testing and Apple's TestFlight sandbox with the configured product. Native desktop watermark placement must be reviewed on a signed physical Mac.
