# 0001 — Native macOS rendering

Status: Observed (retrospective; not a new approval)

Date: 17 November 2026

Evidence: Package.swift; Sources/Aether/Services/OriginalVideoPlayback.swift; AetherEngine.xcodeproj/project.pbxproj. Baseline: `6ce9cad73c08f1bb632c167b8e794c54715945bf`.

## Context

The executable imports AppKit, SwiftUI, AVFoundation and Metal and requires macOS 14.

## Decision

Keep native services and source-frame video playback; support both SwiftPM development and an Xcode App Store target.

## Alternatives considered

A web renderer, cross-platform runtime and frame interpolation are not implemented. Evidence does not establish a historical evaluation of those alternatives.

## Consequences

Native OS integration and rendering control require Mac-only validation and two packaging paths.
