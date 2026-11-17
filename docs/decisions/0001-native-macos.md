# 0001 — Native macOS architecture
Status: observed. Evidence: Package.swift, AetherApp.swift, WallpaperEngine.swift, OriginalVideoPlayback.swift, MetalSceneView.swift.
Context: per-display desktop rendering, OS video and optional atmosphere effects.
Decision: SwiftUI/AppKit app on macOS 14+, AVFoundation original-frame playback and Metal static-art effects.
Alternatives considered: web shell and frame interpolation are retrospective comparisons; no historical selection record was found.
Consequences: native OS integration, Mac toolchain/testing requirement, OS codec limits and physical-display acceptance. Do not claim universal playback.
