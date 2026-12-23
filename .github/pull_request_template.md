<!-- See Docs/RELEASE_PROCESS.md. Pull requests go into `develop`; only releases go into `main`. -->

## What and why

<!-- One change. Link the issue(s): Fixes #… -->

## Release and scope

- Release: 0.xx · Approved scope: <!-- link to the owner's approval -->
- Data changes (settings, library, widget data, login item, iCloud keys): none / <!-- describe + migration test -->
- User-visible: yes / no <!-- if yes, CHANGELOG entry updated -->

## Tests

- [ ] Each bug fix has a test that fails without the fix (name it), or a QA checklist row (ID)
- [ ] `bash Packaging/preflight.sh` on the Mac: pass · N tests · commit <!-- paste the summary line -->
- QA checklist rows to re-run for this change: <!-- e.g. U4, G1 -->

## Review

- [ ] Code review done; findings fixed or answered below
- [ ] Touches purchases, saved data, deletion, App Store compliance or update behaviour: owner looked at it
- [ ] No hidden, environment-switched or remotely switched behaviour in App Store code
- [ ] Security rules kept (`Docs/SECURITY.md`): files, text and links from other people are checked; no way around "Support this art"
- [ ] No change to payments or prices · wallpaper makers called "Artist"
- [ ] Docs updated (module docs, CHANGELOG for user-visible changes)

## Risks and open questions
