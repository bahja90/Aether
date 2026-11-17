# 0002 — Local library and recoverable state

Status: Observed (retrospective; not a new approval)

Date: 17 November 2026

Evidence: Sources/Aether/Services/WallpaperLibrary.swift; Sources/Aether/Services/AutomationManager.swift; Tests/AetherTests/ProductPolishTests.swift. Baseline: `6ce9cad73c08f1bb632c167b8e794c54715945bf`.

## Context

Users import personal originals and expect existing media and settings to survive failures.

## Decision

Use app-owned copies, atomic JSON state, exact corrupt-state backups, ownership-checked deletion and local UserDefaults. There is no Aether cloud account or sync.

## Alternatives considered

In-place editing of originals, silent overwrite of corrupt JSON and cloud persistence are not the implemented approach; historical alternatives are UNVERIFIED.

## Consequences

Offline operation is possible; reinstall/device migration are not a cloud restore feature. Persistence changes require an approved migration plan.
