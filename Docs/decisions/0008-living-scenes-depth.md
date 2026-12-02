# ADR 0008: Living Scenes depth, cursor trail and clock

- Status: accepted (owner approved the 0.57 scope on 2026-12-03)
- Date: 2026-12-03

## Context

Owner feedback: animated wallpapers in other engines feel "rendered, with depth" rather than like videos, and react to the mouse. Aether already had a Metal renderer for still-image atmosphere layers.

## Decision

1. Extend `MetalSceneView` instead of adding a second renderer. Still wallpapers use it when any Living Scenes feature is on (`LivingSceneSettings.needsRenderer`).
2. Depth comes from an on-device model: Apple's Core ML conversion of Depth Anything V2 Small (`apple/coreml-depth-anything-v2-small`, Apache-2.0, palettized 8-bit, ~25 MB). It ships under the neutral extension `.aethermodel` so neither SwiftPM nor Xcode rewrites it. On first use it is copied to a `.mlpackage` and compiled once into the user's Caches folder. Fallbacks are Vision subject lifting (macOS 14+), then a vertical gradient. No image leaves the Mac.
3. Depth maps are cache files only (`~/Library/Caches/<container>/Aether/DepthMaps`), keyed by path, size and modification date. They are not user data, so deleting them is always safe.
4. The pointer is read with `NSEvent.mouseLocation` each frame. This requires no Accessibility or Input Monitoring permission. Aether will never ask for those for effects.
5. Frames are rendered on demand: the renderer skips presenting when the pointer, clock and layers are unchanged.
6. Settings are one JSON value in UserDefaults (`Aether.LivingScene.v1`), plus a list of wallpaper IDs with depth switched off (`Aether.DepthDisabled.v1`). Both are additive; no existing storage changes.
7. Wallpapers never contain code. Effects ship inside the app. The 0.58 scene format will only reference built-in effects by name.

## Consequences

- The app grows by about 25 MB. The first depth map per wallpaper takes a few seconds on the Neural Engine.
- Weather layers and "now playing" information were dropped from the roadmap. Weather was the owner's decision; now playing is blocked since macOS 15.4 and needs private APIs.
- Click effects were not built. Only pointer movement is used.
