# Security rules for every change

Status: standing rule, asked for by the owner on 23 December 2026: the app and the website must be secure by today's standards, against long-known and newly reported attacks, every change follows this practice, and nobody can cheat around "Support this art".

`Packaging/security-check.py` enforces the rules marked **(checked)**. It runs in `Packaging/preflight.sh` and on every pull request (Linux). It catches known mistakes; it does not replace the review questions below.

## What Aether protects

| What | From whom | How |
| --- | --- | --- |
| The Mac and the person's files | Prepared pictures, videos, Scenes, backups, folders | App Sandbox, hardened runtime, checks before decoding, no code in any imported format |
| The person's privacy | Anyone on the network, tracking | HTTPS only, no cookies, no accounts, sharing off by default |
| Artists' work and "Support this art" | Downloading the originals, copies of catalog files, test purchases, edited library files | Originals only from Aether's server for a purchase it checked, watermark inside the public copies, exact-copy recognition, encrypted downloads |
| The release itself | Hijacked build tools, leaked keys | No third-party packages, pinned workflow actions, no secrets in the repository |

## Rules

1. **Pictures and videos nobody at Aether made** are opened through `UntrustedMedia` **(checked for videos)**. Pictures are identified by content, not name, and their size is read before decoding. Movies may not load other files or addresses.
2. **Files from people** (`.aetherscene`, `.aetherbackup`, `project.json`, iCloud data) are bounded before they are read or added up: file size, count, text length, number range. Names must be unique and may not leave their folder.
3. **Text from people** (titles, artist names, slider labels) is shown with `Text(verbatim:)` or as an argument, never as a translation key **(checked)**. Links go through `UntrustedMedia.artistLink`.
4. **Network:** HTTPS to fixed hosts, no `URLSession.shared` **(checked)**, no App Transport Security exceptions **(checked)**, redirects only to allowed hosts, downloads checked by size and SHA-256.
5. **No code from outside:** Aether never starts another program, runs a script or shows a web view **(checked)**.
6. **"Support this art":** only a transaction that Apple signed for this app grants the unlock; refunds take it away. No setting, file, server answer or test purchase may grant it. The server checks the same transaction itself before it sends an original (ADR 0017), so nothing in this public code decides who gets one. An original never goes to public storage, into a log, a widget or an export. Whether a picture has the mark inside it is only known from its checksum (`hasBurnedInMark`), and the app draws its own mark on the desktop either way. When Aether can't tell, or can't draw the watermark, it does not write an unmarked copy. A new place that shows or exports a wallpaper must check `requiresWatermark`.
7. **Consent and state:** a restored or synced file may not turn on sharing, sync, opening at login, or change which upgrade steps ran.
8. **Entitlements:** a new one needs a reason here and in `security-check.py` **(checked)**. Audio input serves effects that follow the microphone or, since 0.67, the sound the Mac plays. Both are off until the person turns them on, keep only a loudness and eight levels in memory, and never write or send sound. A restored or synced file never turns them on.
9. **What Aether sees of other apps:** only which apps run, which one is in front, and where windows are. Titles, contents and keys are never read, and none of it is logged, kept beyond the rules the person made, or sent.
10. **Secrets** never enter the repository **(checked)**. Workflow actions are pinned to a full commit, checkouts don't keep credentials, and permissions stay `contents: read` **(checked)**.

## Before a pull request

- What can a stranger control in this change (file, text, address, date, number)? What happens with the largest, empty and wrong value?
- Does it show, copy or export a wallpaper? Then rule 6 applies, and colors (`ColorLook`) go under the watermark, never over it.
- Does it read or write a new place, or send anything new? Update the privacy text and [saved data](modules/saved-data.md).
- For each release, look at Apple's latest security notes and current reports about image and video decoders, StoreKit and GitHub Actions.

## Reporting a problem

Email contact@aetherart.app. Please don't open a public issue for a security problem.
