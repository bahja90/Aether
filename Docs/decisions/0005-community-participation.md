# 0005 — Pseudonymous community participation

Status: Observed (retrospective; not a new approval)

Date: 17 November 2026

Evidence: Sources/Aether/Services/CommunityStore.swift; Sources/Aether/Views/WallpaperActions.swift. Baseline: `6ce9cad73c08f1bb632c167b8e794c54715945bf`.

## Context

Catalog ratings and private reports are available without an Aether account; usage sharing is optional.

## Decision

Use a local UUID in mutation headers, external API responses for aggregates, opt-in usage events and an explicit participation-deletion request that retains identity on failure.

## Alternatives considered

Authenticated accounts and library synchronization are absent. No historical alternatives review is established by the client.

## Consequences

Resetting local identity may prevent targeting older records. Server authorization/deletion scope is UNVERIFIED until backend evidence is reviewed.
