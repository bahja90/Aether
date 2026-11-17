# 0003 — Verified purchases and optional community
Status: observed. Evidence: PurchaseStore.swift, CommunityStore.swift, Packaging/MONETIZATION_AND_TESTFLIGHT.md.
Context: support unlock must reflect Apple purchases while ratings/reports and optional usage have separate lifecycle.
Decision: verified StoreKit non-consumable entitlements authorize watermark removal; community uses a local pseudonymous ID, server aggregates and opt-in usage. No app accounts/cloud library sync.
Alternatives considered: local premium Boolean or account-backed sync are retrospective comparisons, not documented historical deliberations.
Consequences: no invented unlocks; explicit restore; community deletion retains ID on failure. Server authorization and new-device behavior need independent verification. Local UUID is not authentication.
