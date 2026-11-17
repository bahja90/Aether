# App lifecycle, UI and OS integration

Read [AGENTS.md](../../AGENTS.md) and [architecture](../ARCHITECTURE.md) first. Baseline and uncertainties are in the [audit](../CONTEXT_AUDIT.md).

## Purpose

SwiftUI browser, responsive inspector/sheet, Studio, automation, history and Settings share model objects. Closing the window keeps wallpaper/schedules running; Dock/menu reopen uses a coordinator. Status menu updates avoid SwiftUI scene rebuild loops.

## Key files and interfaces

Paths without a prefix below are under `Sources/Aether/Services/`: App/AetherApp.swift; Services/AppLifecycleDelegate.swift, MainWindowCoordinator.swift, StatusItemController.swift, LaunchAtLoginManager.swift, AudioReactiveMonitor.swift and LayoutCaptureRunner.swift; Models/AppPreferences.swift, AppLayout.swift; Views/.

App dependency injection; `MainWindowCoordinator.show`; `AudioReactiveMonitor.start/stop`; preference setters; views invoke library/engine/service methods.

## Dependencies

Depends on all feature services. LayoutCaptureRunner is opt-in test support, not normal product flow. Diagnostics records local events and a crash marker; Settings exports logs on user action.

## Gotchas

Minimum main window is 820×560 points, not physical pixels. Keep Apply under Author and gallery cards within available width. Keep appearance/preference notifications outside scene reconstruction. Audio opt-in requests OS permission and reduces samples to a transient clamped scalar; stopping must cancel late permission results.

## Change together

If changing layout, inspect Light/Dark, short/narrow windows and sheet/inline details, keyboard/VoiceOver and Reduce Motion. If changing menu visibility, check repeated preference writes and reopen reuse. If changing microphone or diagnostics, check entitlements/privacy strings and no unsolicited uploads. Use approved Monogram identity.

See the [testing matrix](../TESTING.md) for coverage and physical acceptance.
