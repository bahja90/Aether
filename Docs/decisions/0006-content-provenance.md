# 0006 — Separate provenance from rights decisions

Status: Observed (retrospective; not a new approval)

Date: 17 November 2026

Evidence: Content/rights-review.json; Docs/CONTENT_RIGHTS_WORKFLOW.md; commit 6ce9cad73c08f1bb632c167b8e794c54715945bf. Baseline: `6ce9cad73c08f1bb632c167b8e794c54715945bf`.

## Context

Catalog labels, AI-generation statements and title renames do not themselves record reviewed permissions.

## Decision

Preserve stable IDs/hashes/provenance and maintain a separate rights-review register and manual creator permission workflow.

## Alternatives considered

Treating descriptive names or generation statements as automatic clearance is not the documented process. The register does not itself remove or republish content.

## Consequences

Current review entries remain pending; live publication and Apple-console state must be checked independently for an authorized submission task.
