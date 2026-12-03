# Changelog

The SDK (OpenMenuBarKit) and the app (the OpenMenuBar host) are versioned separately. See [RELEASING.md](RELEASING.md).

## SDK

### Unreleased

### 0.3.0

Needs: protocol v1. On older hosts: `OpenMenuBarCustomItem` shows its view in the app's own menu bar status item, as it does when no host runs.

#### Added
- `OpenMenuBarCustomItem`: an item the app draws itself, with any AppKit or SwiftUI view. When the host lists the `custom` feature (ITEMS.md 6), the SDK keeps a window over the item's spot in the row and moves, fades and recolors it with the row. Otherwise the same view goes into an `NSStatusItem`. While ⌘ is held the window lets the mouse through, so ⌘ drag reorders apps as in the menu bar. An app has one connection to the host, so use it on its own, not next to `OpenMenuBarExtra`.
- For the low-level client: `OpenMenuBar.hostFeatures`, `supports(_:)`, `onFrame` with `OpenMenuBarFrame`, and `OpenMenuBarItem.customWidth`. Custom items are never sent to a host that doesn't list `custom`.
- `OpenMenuBarItem.iconTemplate` (`false` draws a PNG icon in its own colors), `OpenMenuBarItem.monoDigits`, and a `symbol` for `OpenMenuBarMenuEntry.item`. Each is only sent to hosts that list its feature; on older hosts the icon is drawn as a template and the others are left out.

#### Upgrading
Nothing to change from 0.2.0. If you `switch` over `OpenMenuBarMenuEntry`, the `.item` case has a sixth value, `symbol`.

### 0.2.0

- Registration and tokens (PROTOCOL.md section 6): `hello` carries a nonce, the token the host gives on first registration is kept in the app's keychain, and later connections check the host's `proof` and answer with `auth`.
- `OpenMenuBar.isHostUntrusted` and `registerAgain()`: when a host can't prove it has the token, the SDK stops connecting until the user asks to register again.
- Speaks protocol version 1 (PROTOCOL.md section 12). Hosts that only speak protocol 0 aren't supported. When a host answers `unsupported`, the SDK falls back to its own status item and tries again only when a host starts.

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

- `welcome` lists the item features the host draws (PROTOCOL.md 6.3, ITEMS.md): `color-icon`, `mono-digits` and `menu-icon`.
- Color icons: a PNG icon with `"template": false` is drawn in its own colors.
- `monoDigits` gives every digit in the title the same width, so a changing number doesn't make the item shift.
- Menu entries can have an icon, in the same shape as the item's.
- Settings > Apps: each app has a menu for its width in the row (default 180 pt, 120, 240, 360 or no limit) and how many items it shows (default 2, 1, 3, 4 or no limit). A width you set also narrows the app's custom items.
- Fixed: the host could crash the first time a SwiftUI popover drew text, because a settings change notification came in during the layout and laid the row out again.
- Fixed: titles that fit but are narrower than 12 pt, such as a single digit, weren't drawn.
- Custom items (ITEMS.md 6): an item with `custom.width` gets an empty spot in the row, up to 400 pt, and its app gets `frame` messages with the spot's screen position, the row's light or dark look, and the row's moves, hides and returns, so the app can draw there with its own window. The row's own animations start 50 ms after the message, with the same duration and curve.
- Settings window from ⋯ > Settings… (⌘,): language (English by default, Korean, Japanese, Simplified Chinese or the system language, applied after a restart), appearance (system, light, dark), position under the menu bar (left, center, right), return delay, hover return and launch at login. The last three moved here from the ⋯ menu.
- Bar style (menu bar, solid, notch, capsule, glass; glass uses Liquid Glass on macOS 26 and later), background opacity from 30% to 100%, and how the bar hides (fade out upward or hide instantly).
- Multiple displays: the bar follows the display with the pointer, or shows on every display (Settings > Displays).
- Update check: looks for a newer `app-X.Y.Z` release on GitHub at launch and once a day (can be turned off), or right away from ⋯ > Check for Updates…. Download opens the release page.
- App icon.
- Asks before a new app shows items: the app gets a waiting spot in the row, and a popover below it shows its name, icon, bundle ID and Team ID, or a note that it's unsigned. Answers are kept; Settings > Apps can turn an app off or remove it.
- Tokens and the HMAC check from PROTOCOL.md section 6.
- Signatures are checked on the running code as the kernel validated it, so an app updated or rebuilt on disk while it runs is no longer rejected until it restarts.
- Items draw `tooltip`, `badge`, `progress`, `dot` and `busy`, show flash text in place of the title and blink for attention.
- Right click shows `altMenu` followed by "Hide <App>". Items without `altMenu` send `click` with `button: "right"`. Clicks carry modifier keys.
- Drag an app's items to reorder apps; the order is kept per app. Hidden apps are listed in Settings > Hidden Apps to show them again.
- Per-app limits in the row: the first 2 items, the rest folded into a `+N` menu, at most 180 pt per app with titles truncated.
- Files dropped on an item with `acceptsDrop` are passed to its app.
- While the bar is hidden, a thin line under the menu bar shows the time left before it returns.
- Fixed: after hiding with the fade, the invisible bar kept catching clicks where it had been.
- Fixed: the bar stayed visible over full-screen apps. It now hides on any display a full-screen app covers, including Macs with a notch.
- Settings are split into General, Bar and Apps tabs.
- Speaks protocol version 1 only. Apps built with OpenMenuBarKit 0.x (protocol 0) get `unsupported` and keep their own status item until they update to OpenMenuBarKit 0.2.0.

### 0.1.0

First release.

- Row under the right end of the menu bar, as tall as the menu bar. Slides up on ⌃ and comes back after a set time, or right away when the pointer reaches the menu bar. Hidden in full-screen spaces.
- Items with template icons, titles and menus. `action: "event"` items send `click` with the item's frame.
- ⋯ menu with hide, about and quit.
- Protocol version 0 host: candidate ports 47621 to 47625, `probe`, one host at a time, `openmenubar-host` URL scheme, peers identified by code signature.
- Localized in English, Korean, Japanese and Simplified Chinese.

Not yet implemented: registration prompt, token and `auth` (PROTOCOL.md section 6), badge, progress, dot and busy drawing, per-client limits.
