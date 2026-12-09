# 0014 — Release cycles, local preflight and update safety

Status: Accepted
Date: 9 December 2026
Evidence / owner approval: the owner asked on 9 December 2026 for Aether to be developed, tested and reviewed the way a development company works, to stop finding and fixing bugs one by one and to save GitHub and Claude usage. He approved the process and the CI changes on 9 December 2026 ("Yes, adopt all of it").

## Context

0.64 reached users' hands as 16 builds in 4 days, each patched after the owner found the next bug. GitHub macOS runners used about 184 minutes from 1 to 9 December (about 1,840 of the free plan's 2,000 minutes, at 10× for macOS). About 13 submissions in one week preceded a guideline 5.6 rejection caused by leftover update and test code. Two problems (no window after a login launch, widgets stuck on the placeholder) appeared only after updating.

## Decision

- Work in release cycles: `develop` for the next release, `main` only for shipped builds, pull requests with tests and code review, one release candidate tested as a whole with [QA_CHECKLIST.md](../../QA_CHECKLIST.md), one App Review submission per release ([RELEASE_PROCESS.md](../RELEASE_PROCESS.md)).
- Automated checks run on the owner's Mac with `Packaging/preflight.sh`; GitHub runs only the Linux metadata and App Store compliance checks on pull requests.
- `Packaging/appstore-compliance-check.py` fails on environment-switched code, update feeds, code loading or swizzling in the App Store target.
- Every release is tested as an update, not only as a fresh install, and 0.65 adds self-repair after updates ([plans/update-safety.md](../plans/update-safety.md)).

## Consequences

The owner tests less often but with a complete checklist, and reports findings in batches. Fixes wait for the next candidate unless they are P0. The CI changes are applied with this record; `develop` is created from `main` when the 0.65 cycle starts. The checklist and preflight have to be kept up to date as features change.
