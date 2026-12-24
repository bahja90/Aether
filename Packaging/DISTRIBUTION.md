# Distribution preparation

## Developer ID distribution

Requires Apple Developer membership, a Developer ID Application certificate/private key in the Mac keychain and completed QA_CHECKLIST.md. Store Apple notarization credentials locally with `xcrun notarytool store-credentials`; do not commit credentials or certificates.

Set `AETHER_SIGN_IDENTITY` to your Developer ID identity and run:

```sh
bash Packaging/sign-and-notarize.sh /path/Aether.app /path/new-output aether-notary
```

The script copies the app into a new directory, signs with hardened runtime, submits to Apple, staples/verifies notarization, and creates a distribution ZIP/checksum. It refuses an existing output directory. Running it submits the app externally to Apple. It has not been executed in this Linux workspace.

0.42 includes `Aether.entitlements` with the hardened-runtime audio-input entitlement and an Info.plist microphone usage declaration. Capture is off until the user explicitly enables it. Test permission denial, hardware changes, suspension and quitting in the actual signed build. This entitlement does not enable App Sandbox. Since 0.67 `NSAudioCaptureUsageDescription` explains the Mac's own sound as a second source; macOS asks for that permission separately.

Owner-dependent release blockers: Developer ID certificate/private key and notarization keychain profile; HTTPS production artifact/catalog hosting; distribution rights and source-resolution masters for premium content. Do not send certificates, private keys or passwords in chat; configure them in the signing Mac's keychain or approved secret storage.

Host the archive and manifest over HTTPS. The current update client offers a download link; it does not install or cryptographically validate updates. Add a signed updater before claiming automatic updates.

## TestFlight feasibility

The Swift package is not yet an App Store archive project. Create a macOS app target in Xcode with these sources/resources, register the bundle identifier in App Store Connect and configure App Sandbox with user-selected read-only access. Validate imports are copied while security-scoped access is held.

Physical Mac gates:

- Desktop windows, Finder icons, Spaces, Mission Control and Stage Manager under App Sandbox.
- Imports, persistent library, poster save panel and relaunch.
- SMAppService login registration and full-screen detection/privacy permissions.
- Runtime Metal shader compilation and texture rendering under sandbox and hardened runtime.
- Sleep/wake, thermal/battery policies and external monitors.

Then archive, validate and upload through Xcode Organizer. Complete privacy, export-compliance and beta review information. External TestFlight testing may require beta review. Membership, certificates and submission remain owner-dependent steps.
