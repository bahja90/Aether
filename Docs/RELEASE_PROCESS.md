# Aether release process

Status: **adopted 9 December 2026** (the owner approved the process and the CI changes).

Aether is built the way a small product company builds an app: work is collected into a
release, developed and reviewed on a shared branch, checked automatically, tested once as a
whole release candidate, and only then shipped. Bugs found while testing go into the next
release candidate together, not into a new build each.

## Why this changed

| What happened (0.64, 5–9 December 2026) | What it cost |
| --- | --- |
| 16 builds of one version handed over in 4 days (0.64 → 0.64.15), each one tested, then patched | The owner's evenings, a Claude thread per bug, two builds that did not compile on his Mac |
| A GitHub macOS check on most pushes | 184 macOS runner minutes from 1–9 December, about 1,840 of the free plan's 2,000 monthly minutes (macOS minutes count 10× on the free plan) |
| About 13 App Store / TestFlight submissions in one week, one with leftover hidden code | Guideline 5.6 rejection of every build |
| Problems that only show after an update (login launch with no window, widgets stuck on the placeholder) | Found by the owner, after handover |

## Roles

| Role | Who | Responsibilities |
| --- | --- | --- |
| Product owner | Mohamed | Chooses what goes into each release, does the acceptance test from the checklist, approves merging to `main` and every App Store step |
| Development, code review, QA automation, release management | Claude | Builds the release, reviews every change before merge, runs the automated checks and the scripted QA on the Mac, writes release notes, keeps README / CHANGELOG / RELEASE_STATUS true |

## Branches

```
main      ●───────────────────────●────────────●      what Apple has (live or in review), tagged v0.64.15, v0.65.0 …
           \                     /            /
develop     ●──●──●──●──●──●──●──●──●──●──●──●         the next release; every change arrives by pull request
               \  /  \  /     \  /
work           PR    PR        PR                     one branch per piece of work (claude/…)
hotfix/0.65.1  (only for a P0 in a live release: branch from the main tag, fix, ship, merge back)
```

- `main` changes only when a release ships. Merging to `main` needs the owner's go-ahead.
- `develop` is created from `main` at the start of the 0.65 cycle. Pull requests into
  `develop` can be merged by Claude once they meet the [definition of done](#definition-of-done)
  inside a scope the owner approved.
- A tag `vX.Y.Z` marks every build that was uploaded to App Store Connect.

## The release cycle

One release roughly every two weeks, or sooner when an approved batch is ready. One App Review
submission per release.

| Stage | What happens | Exit criteria |
| --- | --- | --- |
| 1. Collect | Every bug or idea becomes a GitHub issue (free; no Actions minutes) with a severity. The owner reports everything he finds in one message or issue per test session, using the bug template. | Issue has steps, expected, actual, version/build, Mac and macOS |
| 2. Plan | Claude proposes the release scope: which issues, risks, data changes, App Store impact. | Owner approves the scope |
| 3. Develop | Work branches → pull requests into `develop`. Each PR has its tests and a code review. No builds are handed over in this stage (a design preview is fine, but it is not a release candidate). | Every PR meets the definition of done |
| 4. Release candidate | Feature freeze. Bump version and build once, update README, CHANGELOG, RELEASE_STATUS. Run `bash Packaging/preflight.sh --install-check` on the Mac. Claude runs the scripted QA (see [QA_CHECKLIST.md](../QA_CHECKLIST.md), automated rows). | Preflight green; no open P0/P1 |
| 5. Acceptance test | Claude hands over the candidate with a pinned source link (`…/archive/<commit>.zip`) and the checklist. The owner tests in one sitting (smoke rows for every candidate, full checklist for the last one) and reports all findings at once. | Checklist filled in |
| 6. Triage | P0 and P1 are fixed in one batch → next candidate (new version and build). P2 and P3 move to the next release. At most two fix rounds: if a third is needed, the release waits instead of shipping broken. | No open P0/P1 |
| 7. Ship | Follow the [ship checklist](SHIP_CHECKLIST.md). Owner says go → merge `develop` into `main`, tag, archive in Xcode from `main`, upload. Install through TestFlight on the owner's Mac (this is the real update path users take) and run the update rows of the checklist. Update App Review notes, then submit with **manual release**. | Approved by Apple; owner releases |
| 8. Watch | Check crashes in Xcode Organizer and App Store reviews for a week. Only a P0 justifies a hotfix; everything else waits for the next cycle. | — |

### Severity

| Level | Meaning | Handling |
| --- | --- | --- |
| P0 | Crash, data loss, app can't be used, purchase broken, App Store rejection risk | Blocks the release; hotfix if already live |
| P1 | A main feature broken or a regression from the last release | Blocks the release |
| P2 | Works but wrong or awkward (layout, wording, slow) | Next release |
| P3 | Polish, ideas | Backlog |

## Definition of done

**A pull request is done when:**

1. It does one thing that is in the approved scope, and its description follows the PR template.
2. Every bug fix comes with an automated test that fails without the fix (or, when that is
   impossible on macOS, a checklist row that reproduces it, named in the PR).
3. `bash Packaging/preflight.sh` passed on the Mac for the PR's last commit (or the quick mode
   for documentation and test-only changes), recorded in the PR.
4. Code review is done: Claude's review of the diff, findings fixed or explained. Changes to
   purchases, saved data and migrations, deletion, App Store compliance or anything users see
   after an update also get the owner's look before merge.
5. Docs are true: module docs, and for user-visible changes the release's CHANGELOG entry.
6. Nothing changes payments, prices or in-app purchase products. Wallpaper makers are "Artist".
7. No environment-variable switches, remote switches, hidden menus or dormant features in App
   Store code (`Packaging/appstore-compliance-check.py` enforces the mechanical part), and the
   [security rules](SECURITY.md) are kept (`Packaging/security-check.py`).

**A release is done when:**

1. All its PRs are merged into `develop`; preflight is green on the release commit.
2. The QA checklist is complete for the final candidate, including the update rows run from a
   TestFlight install over the previous App Store version.
3. Version and build are new; README (Current version, What's new, Current features), CHANGELOG,
   RELEASE_STATUS and the in-app What's New agree.
4. App Review notes describe this version; screenshots and privacy answers match the app.
5. The owner approved the merge to `main` and the submission.

## Updates must be safe for users

Most of today's problems only appeared after an update. Every release therefore:

- Lists its **data changes** in the PR and release notes (new or renamed settings, library format,
  shared widget data, login item, iCloud keys). A data change needs a migration with a test that
  starts from the previous App Store version's saved data.
- Lets the app repair itself after an update: the plan in
  [plans/update-safety.md](plans/update-safety.md) (proposed for 0.65) records the last version
  that ran, runs migrations once, refreshes every widget and re-checks the login item.
- Is tested by updating, not only by installing fresh: the final candidate is installed through
  TestFlight over the version that is on the App Store, with an existing library, playlists, a
  purchase and widgets on the desktop.

## Continuous integration

GitHub's macOS runners are the most expensive part of the free plan, and the owner's Mac runs the
same checks for free on the real hardware. The rule is: **the Mac runs the tests; GitHub runs
only cheap Linux checks.**

| Workflow | Before 9 December 2026 | Now |
| --- | --- | --- |
| `community-validation.yml` | Linux metadata check on every PR push; macOS tests when a commit says `[run checks]` | PRs into `develop` and `main` only; Linux job runs `release-version.py --check` and `appstore-compliance-check.py` (about 1 Linux minute). The macOS job runs only by manual dispatch, e.g. when the Mac is unavailable |
| `appstore-archive.yml` | macOS archive on pushes to `main` touching the project | Manual only (the real archive is made in Xcode on the Mac) |
| `macos-build.yml` | Skipped unless `[release-build]` | Manual only: packages a preview app and clean App Store screenshots when the owner asks |
| `playback-tests.yml` | Manual duplicate of the validation job | Removed |

Expected cost: about 1 Linux minute per PR update and no macOS minutes in a normal cycle. If an
independent clean-machine check is wanted, one manual macOS run on the final candidate costs
about 10 runner minutes (about 100 of the 2,000 free).

Caching is not worth adding: the package has no third-party dependencies, and the macOS jobs no
longer run automatically.

## Keeping Claude usage low

- One thread per release cycle does the development, instead of one thread per bug.
- Bugs are reported in batches with the template, so they are reproduced and fixed together.
- QA on the Mac runs `Packaging/preflight.sh` and scripted checks first; screen-by-screen
  walkthroughs with computer use are kept for the final candidate.
- Builds are not handed over during development, so there is nothing to re-test between fixes.

## Handover rules (unchanged)

- Every handed-over build has a new version **and** a new build number.
- README is updated with every release; give a pinned archive link (`/archive/<commit>.zip`), not
  only the branch.
- Wallpaper makers are "Artist", never "Author".
- No change that affects payments or what the owner pays for services.
