# Playback, displays and interface
Purpose: apply still/video wallpapers per display without losing a working desktop on failure.
Key files: WallpaperEngine.swift, OriginalVideoPlayback.swift, DisplayManager.swift, SystemStateMonitor.swift, MetalSceneView.swift, AudioReactiveMonitor.swift; Views/WallpaperMediaView.swift, WallpaperDetailView.swift, WallpaperStudioView.swift, DiscoverView.swift; Models/AppLayout.swift, PlaybackPolicy.swift, CropPosition.swift.
Interfaces: engine.apply, restoreAssignments, reconcileDisplays, updatePlaybackPolicy, setPlaybackRate; shared preferences drive views and status item.
Gotchas: source frames, not frame interpolation; 0.5×–2× playback; OS decoding determines compatibility and no extended converter is bundled. Display UUIDs preserve disconnected assignments. Pause conditions combine; clearing one must not override manual pause. Audio is opt-in loudness only.
If changing layout, test 820×560 and wide windows, full columns, inline/sheet details, Apply beneath Author, direct sort menu, footer, keyboard and Reduce Motion. If changing rendering, check Fill/Fit/crop, portrait, reconnect, Spaces, sleep/wake and battery policies.
Tests: OriginalVideoPlaybackTests, PlaybackPolicyTests, PortraitDisplayTests, Batch41Tests, SceneTests, ProductPolishTests, MainWindowCoordinatorTests. Fixture captures do not certify physical display behavior.
