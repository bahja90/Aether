# Aether macOS design rules

Aether follows Apple’s [Designing for macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos) guidance.

## Product rules

- Use native SwiftUI and AppKit controls, materials, menus, inspectors, and window behaviors.
- Make productive use of large displays without creating excessive information density.
- Keep the primary window resizable and usable across supported display configurations.
- Prefer visible split-view navigation and an inspector over unnecessary modal sheets.
- Put commands in the menu bar and provide keyboard shortcuts for frequent actions.
- Support keyboard-only navigation, VoiceOver labels, pointer hover feedback, and Reduce Motion.
- Preserve precision for cropping, focal-point, and per-display choices.
- Let people personalize display assignments, presentation mode, category, favorites, and playback speed.
- Keep dynamic wallpaper-derived color subordinate to content legibility and system accessibility settings.
- Handle transitions between active and inactive app states without interrupting the desktop wallpaper.

## Batch 1 constraints

- macOS 14 or newer.
- Apple Silicon (`arm64`) only.
- Native sidebar for categories and native inspector for wallpaper configuration.
- Static and Animated are filters inside content categories, not primary navigation destinations.
- Every imported asset records its pixel dimensions and display compatibility.
