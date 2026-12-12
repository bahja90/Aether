# Saved data as 0.64.15 (79) left it

Synthetic, hand-made data in the formats Aether 0.64.15 wrote (no real user data). Used by
`Release065Tests` to check that 0.65 and later open what the previous App Store version saved.

| File | Where 0.64.15 keeps it |
| --- | --- |
| `Library.json` | `~/Library/Application Support/Aether/Library.json` (`__FIXTURE__` is replaced by the test's folder) |
| `Wallpapers/` | Imported files next to it |
| `Automation.json` | Playlists, schedules, day and night |
| `defaults.plist` | A few standard settings (no `Aether.LastRunVersion`: 0.64 never wrote it) |
| `widget.plist` | The app group's widget keys (no `schemaVersion`: 0.64 never wrote it) |

When a release changes one of these formats, add a fixture folder for the version that is on the
App Store at the time and keep this one.
