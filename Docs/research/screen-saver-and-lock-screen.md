# Research: a real macOS screen saver and video on the lock screen (5 December 2026)

The owner asked for both in 0.64, to be built only if Apple's rules allow it for an App Store app.

## A real macOS screen saver (System Settings → Screen Saver)

- A macOS screen saver is a `.saver` bundle installed in a `Library/Screen Savers` folder.
- App Store Review Guideline 2.4.5(ii) says apps "cannot install code or resources in shared
  locations". Apple's Developer Technical Support confirms on the developer forums that screen
  savers can't be distributed through the Mac App Store; apps that tried were rejected.
- Third-party screen savers also have trouble on macOS 26: developers report that they don't
  appear in the list in some versions.

**Conclusion:** not possible for the App Store version of Aether. Aether's own screen saver
(Settings → Screen Saver, per display, 0.64) is the App Store-compatible way, and is what other
App Store wallpaper apps do. A `.saver` could only be offered as a separate download outside the
App Store, signed with Developer ID (not planned).

## Video on the lock screen

- Apps that do it on macOS 26 (Backdrop 2.0, Wallper, Phosphene) use undocumented parts of
  Apple's wallpaper system (reverse-engineered `WallpaperExtensionKit` / Aerials integration).
  Their developers describe it as reverse engineering, and report that it can crash the
  wallpaper extension (black lock screen) and that macOS updates reset it.
- App Store Review Guideline 2.5.1 allows public APIs only. Whether Apple has accepted one of
  these apps on the Mac App Store with this feature: UNVERIFIED.

**Conclusion:** not built. It would risk App Review rejection and break with macOS updates.
Since 0.64 the lock screen and login screen show a soft blurred copy of the current wallpaper
(`DesktopStandIn`), which uses only the public `NSWorkspace.setDesktopImageURL`.

Revisit if Apple publishes a wallpaper or screen-saver extension API.
