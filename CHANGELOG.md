# Changelog

The SDK (OpenMenuBarKit) and the app (the OpenMenuBar host) are versioned separately. See [RELEASING.md](RELEASING.md).

## SDK

### Unreleased

### 0.1.0

First release.

- `OpenMenuBarExtra`: a drop-in replacement for `MenuBarExtra`. With a host running, the item goes to the OpenMenuBar row and clicking it opens the same content as a popover. Without one, it falls back to the menu bar.
- `OpenMenuBarModePicker` and `OpenMenuBarMode`: let users choose automatic, menu bar only, or OpenMenuBar only.
- `OpenMenuBarExtraModel.shared(id:)` with `isConnected` and `showsMenuBarIcon` for settings screens.
- `OpenMenuBar`: the low-level client. Finds the host on candidate ports 47621 to 47625, reconnects with backoff and on `openmenubar.host.ready`, waits 2 seconds before falling back to the menu bar.
- Localized in English, Korean, Japanese and Simplified Chinese.

Implements protocol version 0. Not yet implemented: registration prompt, token and `auth` (PROTOCOL.md section 6).

## App

### Unreleased

- Settings window from ⋯ > Settings… (⌘,): language (English by default, Korean, Japanese, Simplified Chinese or the system language, applied after a restart), appearance (system, light, dark), position under the menu bar (left, center, right), return delay, hover return and launch at login. The last three moved here from the ⋯ menu.
- Bar style (menu bar, solid, notch, capsule, glass; glass uses Liquid Glass on macOS 26 and later), background opacity from 30% to 100%, and how the bar hides (fade out upward or hide instantly).
- Multiple displays: the bar follows the display with the pointer, or shows on every display (Settings > Displays).
- Update check: looks for a newer `app-X.Y.Z` release on GitHub at launch and once a day (can be turned off), or right away from ⋯ > Check for Updates…. Download opens the release page.
- App icon.

### 0.1.0

First release.

- Row under the right end of the menu bar, as tall as the menu bar. Slides up on ⌃ and comes back after a set time, or right away when the pointer reaches the menu bar. Hidden in full-screen spaces.
- Items with template icons, titles and menus. `action: "event"` items send `click` with the item's frame.
- ⋯ menu with hide, about and quit.
- Protocol version 0 host: candidate ports 47621 to 47625, `probe`, one host at a time, `openmenubar-host` URL scheme, peers identified by code signature.
- Localized in English, Korean, Japanese and Simplified Chinese.

Not yet implemented: registration prompt, token and `auth` (PROTOCOL.md section 6), badge, progress, dot and busy drawing, per-client limits.
