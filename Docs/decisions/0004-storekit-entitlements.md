# 0004 — Verified StoreKit authority

Status: Observed (retrospective; not a new approval)

Date: 17 November 2026

Evidence: Sources/Aether/Services/PurchaseStore.swift; Sources/Aether/Views/PurchaseControls.swift. Baseline: `6ce9cad73c08f1bb632c167b8e794c54715945bf`.

## Context

One-time support removes catalog watermarks; local flags must not grant a paid entitlement.

## Decision

Use verified non-consumable StoreKit current entitlements and transaction updates, with explicit Restore Purchases.

## Alternatives considered

Preference-based premium flags and an Aether payment backend are not implemented; historical consideration is UNVERIFIED.

## Consequences

Apple transaction state is authoritative; offline/error/cancel/pending/revocation need integration acceptance. Local watermark tests alone do not validate purchases.
