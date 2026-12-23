# Aether ship checklist

Stage 7 of the [release process](RELEASE_PROCESS.md). Each step that touches `main`,
App Store Connect or users needs the owner's go-ahead. The 0.51-era gates are in
[RELEASE_CHECKLIST.md](../RELEASE_CHECKLIST.md).

## Before asking for the go-ahead

- [ ] First submission from the new developer account: [NEW_ACCOUNT.md](NEW_ACCOUNT.md) done.
- [ ] Final candidate's QA checklist complete; no open P0 or P1 issues.
- [ ] `bash Packaging/preflight.sh --install-check` green on the release commit (summary attached).
- [ ] Version and build are new; README, CHANGELOG, RELEASE_STATUS and What's New agree.
- [ ] Data changes listed, each with a migration test from the previous App Store version.
- [ ] 0.66 and later: the website that sends the originals is live, and a sandbox purchase, restore and refund were tried against it (QA rows S6 to S10).
- [ ] App Review notes drafted for this version (what is new, how to reach each feature, the purchase).

## Ship (owner's go-ahead)

- [ ] Merge `develop` into `main`; tag `vX.Y.Z` on the merge commit.
- [ ] In Xcode on the Mac: open `AetherEngine.xcodeproj` from `main` at the tag, Product → Archive → Distribute → App Store Connect.
- [ ] After archiving: `bash Packaging/preflight.sh --install-check`. Every archive registers its `ArchiveIntermediates` copy with Launch Services (seen with 0.64.16); unregister it (`lsregister -u`, widget first) so the desktop widgets keep finding the /Applications copy.
- [ ] TestFlight: install over the current App Store version on the owner's Mac; run the update rows (U2–U5) and the smoke rows.
- [ ] App Store Connect: version field, What's New, review notes, screenshots, privacy answers; choose **Manually release this version**; submit.
- [ ] After approval: the owner releases; RELEASE_STATUS records the date.

## After release

- [ ] Xcode Organizer crashes and App Store reviews checked daily for a week.
- [ ] Remaining P2/P3 issues moved to the next release's milestone.
- [ ] `develop` updated from `main` if a hotfix shipped.
