# 0007 — Localization and shared design tokens

Status: Accepted

Date: 2 December 2026

Evidence / owner approval: Owner approved design Batch 2 and feature Batch 3 on 2 December 2026 (delegated ownership, see AGENTS.md). Implementation: `Sources/Aether/Views/AetherTheme.swift`, `Sources/Aether/Resources/{de,ar}.lproj/Localizable.strings`, `Tests/AetherTests/DesignBatchTests.swift`.

## Context

Screens used ad-hoc spacing, radii and fonts, and the window background was a translucent gradient that let light content show through in Dark mode. All UI text was English-only although the owner and likely early users read German and Arabic.

## Decision

- `AetherTheme` holds shared spacing, radius and type tokens. `AetherBackground` always paints the opaque window background first, then a wallpaper-derived tint capped at 14 % (Light) / 22 % (Dark) and 6 % with Increase Contrast.
- English source strings are the localization keys. German (`de`) and Arabic (`ar`) translations ship as classic `Localizable.strings` files, registered in SwiftPM (`defaultLocalization: "en"`), the Xcode target (variant group, `knownRegions`) and copied into the direct-distribution app's main bundle. Category and section names use a `localized…Title` accessor; the English value remains the stable identifier.
- Publisher catalog titles, authors and tags are **not** translated (publisher-managed metadata).
- Arabic relies on SwiftUI's automatic right-to-left mirroring; no custom RTL layout code.

## Alternatives considered

String Catalogs (`.xcstrings`) were not used because SwiftPM command-line builds in CI need to resolve the same resources without Xcode's catalog compiler; this can be revisited. Translating catalog metadata was rejected because titles carry rights/provenance meaning.

## Consequences

New UI text must be added to both `.strings` files; `DesignBatchTests` fails when the German and Arabic key sets differ, a format specifier mismatches, or a sidebar category lacks a translation. German and Arabic wording was machine-authored and is **UNVERIFIED** by a native reviewer; Arabic RTL layout is **UNVERIFIED** on a physical Mac.
