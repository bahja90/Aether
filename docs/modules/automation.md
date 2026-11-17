# Automation
Purpose: local wallpaper playlists, schedules and day/night rotation.
Key files: Services/AutomationManager.swift; Models/Automation.swift, DayNightProfile.swift; Views/AutomationView.swift.
Interfaces: createPlaylist, updatePlaylist, activate, stop, tick, setDayNight, addSchedule. Requires library, engine and display manager.
Gotchas: persisted interval is minutes, UI accepts a whole-number field plus Minutes/Hours/Days; valid range is one minute–365 days. Invalid drafts preserve the prior interval. Shuffle edits must not reset countdown. Rotate downloaded media only; favorites playlists track favorites; avoid immediate repeats when possible.
If changing timing, check overflow, saved legacy data, display migration, empty/deleted media, overnight day ranges, time-zone/DST and sleep/wake.
Tests: AutomationModelTests, PipelineTests, Batch41Tests. Real timer/DST/sleep acceptance remains manual.
