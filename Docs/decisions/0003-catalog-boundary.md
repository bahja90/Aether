# 0003 — Publisher catalog and protected cache

Status: Observed (retrospective; not a new approval)

Date: 17 November 2026

Evidence: Sources/Aether/Services/RemoteWallpaperCatalog.swift; Sources/Aether/Services/ProtectedCatalogCache.swift; Docs/Development-Pipeline.md. Baseline: `6ce9cad73c08f1bb632c167b8e794c54715945bf`.

## Context

A published catalog must refresh without corrupting local imports; downloaded artwork must work offline.

## Decision

Validate pinned HTTPS schema-v3 manifests, stable IDs and exact asset hashes/sizes, then encrypt catalog originals with AES-GCM and a device-only Keychain key. Materialize private session copies for native playback.

## Alternatives considered

Bundled original artwork and legacy plaintext catalog storage appear in historical docs; the current implementation supersedes them. Signed manifests/private asset delivery are not implemented.

## Consequences

Failed updates keep valid state; host changes need coordinated manifest/client changes. Public R2 remains public and cache encryption is not DRM.
