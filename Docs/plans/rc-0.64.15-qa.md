# Plan: first full QA pass, 0.64.15 (79) as release candidate 1

Status: **proposed 9 December 2026.** Steps on the owner's Mac and in App Store Connect need his
go-ahead.

## Where things stand

- 0.64.15 (79) is waiting for App Review (resubmitted 9 December after the guideline 5.6
  rejection). Its code is on PR #34, not merged into `main`.
- On the owner's Mac it built, all 249 tests passed and it was uploaded. The App Store
  compliance check passes on it (and finds 12 problems in 0.64.13 on `main`, the rejected code).
- The grey widget placeholder after installing it was traced to old Xcode copies registered on
  the owner's Mac, not to the app's code.

## Approach

Treat 0.64.15 as the first release candidate of 0.64 instead of patching it again. Nothing new
is built until the pass is complete; every finding is collected, triaged once and fixed in 0.65.

| Step | Who | What | Time |
| --- | --- | --- | --- |
| 1 | Owner | In App Store Connect, confirm the version is set to **Manually release this version**, so an approval does not go live before QA finishes | 2 min |
| 2 | Claude on the Mac | `bash Packaging/preflight.sh --install-check` at PR #34's last commit; record the summary in the candidate issue | 15 min, unattended |
| 3 | Claude on the Mac | Scripted and on-screen rows that don't need the owner's hands: A1–A3, W2–W6, G1–G4, F1–F7, L2–L3, R1–R3. Apply/Try on the desktop changes the owner's wallpaper, so ask first or restore it afterwards | 45 min |
| 4 | Owner | Rows that need a person or hardware: U2/U3 (update from the App Store version via TestFlight), U5/W1 (log out and in), D2–D7 (second display, sleep, battery, lock screen), G2/G6, P1–P2 (sandbox purchase), L1 (VoiceOver). One sitting; all findings in one issue | 45 min |
| 5 | Claude | Triage: P0 → decide with the owner (developer-reject the submission, or release and hotfix); P1–P3 → issues in the 0.65 milestone | 15 min |
| 6 | Owner's go-ahead | After Apple approves and no P0 is open: merge PR #34 into `main`, tag `v0.64.15`, create `develop` from `main`, release on the App Store | — |
| 7 | Claude | Start the 0.65 cycle: approved CI changes, then batch 1 = [update safety](update-safety.md) and the P1/P2 findings from this pass | — |

## Coordination

- "Fix app window and widget controls": its widget finding needs no code change for 0.64.15.
  Any code improvement it proposes goes into 0.65 on `develop`, unless it is a P0.
- "Fix App Store rejection and resubmit": owns the review conversation with Apple; this pass
  does not resubmit anything.

## Output

- One GitHub issue "QA 0.64.15 (79) RC1" with the filled-in results table.
- A 0.65 milestone holding every finding with its severity.
