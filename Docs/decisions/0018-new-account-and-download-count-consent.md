# 0018 — One identity for the new account, and consent for the download count

Status: Proposed
Date: 23 December 2026
Evidence / owner approval: the owner asked on 23 December 2026 for the tests and polish needed to submit Aether from his new developer account. Accepted when he agrees to merge it.

## Context

A bundle ID stays with the account that first uploaded a build with it, so the new account needs a new one. The bundle ID, team, app group, widget ID and purchase ID were written in about twenty files. Separately, App Review guideline 5.1.1(ii) asks for consent before usage data is collected, "even if such data is considered to be anonymous", and a way to withdraw it. The download count for artists was sent for everyone and could not be turned off, and the app had no link to its privacy policy (5.1.1(i)).

## Decision

- `Packaging/app-identity.py` changes the whole identity together, and its `--check` runs in preflight and on pull requests. The IDs stay as they are until the new account exists.
- The download count is sent only when `Aether.CountDownloads` is on. The last page of the welcome shows the switch, off, and stores it when the person finishes that page. A switch that is already on is not consent under EU rules, so nothing is counted unless the person turns it on. Settings → General → Community and Privacy has the same switch. Someone who updates from an earlier version starts with it off.
- A backup never carries that choice to another Mac, like the other sharing choices.
- The privacy policy is linked in the welcome, Settings (General and About) and the Help menu.

## Alternatives considered

- Reading the purchase ID from the bundle ID at run time: rejected, a wrong build would silently ask for a product that doesn't exist.
- Folding the count into Share usage statistics: rejected, that one sends an installation identifier and is off by default, so artists would see almost no downloads.

## Consequences

- Artists' download counts cover only people who turned the switch on, so they are lower than before.
- The website's privacy policy describes the switch.
