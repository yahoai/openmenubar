# Changelog

The SDK (OpenMenuBarKit) and the app (the OpenMenuBar host) are versioned separately. See [RELEASING.md](RELEASING.md).

## SDK

### Unreleased

### 0.3.1

Needs: protocol v1. On older hosts: `isInRow` stays `false`.

#### Added
- `OpenMenuBarCustomItem.isInRow` and `onRowChange`: whether the item is drawn in the OpenMenuBar row right now. An app that keeps its own status item (and creates the custom item with `mode: .openMenuBar`) can remove that status item while this is `true`.

#### Upgrading
Nothing to change from 0.3.0.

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

### 0.1.0

First release. Speaks protocol version 1 ([PROTOCOL.md](PROTOCOL.md)) and draws the item features in [ITEMS.md](ITEMS.md): `color-icon`, `mono-digits`, `menu-icon` and `custom`. Apps built with OpenMenuBarKit 0.1.0 (protocol 0) get `unsupported` and keep their own status item until they update to 0.2.0 or later.

- The row sits under the menu bar and is as tall as it, on the right by default (left or center in Settings). It follows the display with the pointer or shows on every display, and hides on any display a full-screen app covers.
- ⌃ slides the row up (or hides it instantly) for a set time, and a thin line under the menu bar shows the time left. Resting the pointer on the menu bar brings it back early.
- Items show icons (SF Symbols or PNG, as templates or in their own colors), titles (with `monoDigits` for changing numbers), tooltips, badges, progress, a dot, a spinner, flash text and attention blinks. Menus have icons, submenus and shortcut labels. Right click shows `altMenu` followed by "Hide <App>". `action: "event"` items send `click` with the item's frame and the modifier keys, and items with `acceptsDrop` take dropped files.
- Custom items: an empty spot up to 400 pt wide that the app draws in with its own window. `frame` messages keep that window on the spot as the row moves, hides, comes back or switches between light and dark.
- Each app shows its first 2 items with a `+N` menu for the rest, within 180 pt. Both limits can be changed or lifted per app in Settings > Apps. Drag an app's items (⌘-drag on a custom item) to reorder apps. Apps hidden from the right-click menu can be shown again in Settings.
- Before a new app shows items, a popover under its waiting spot shows its name, icon, bundle ID and Team ID, or that it's unsigned. Answers are kept and can be changed in Settings > Apps. Registered apps and the host then check each other with a token (PROTOCOL.md section 6). Signatures are read from the running code, so an app rebuilt on disk while it runs isn't rejected.
- Settings (⋯ > Settings…, ⌘,): language, light or dark, bar style (menu bar, solid, notch, capsule, or glass with Liquid Glass on macOS 26 and later) and opacity, position, displays, how the bar hides, return delay, launch at login and update checks.
- Checks GitHub for a newer release at launch and once a day, or from ⋯ > Check for Updates….
- Localized in English, Korean, Japanese and Simplified Chinese.
