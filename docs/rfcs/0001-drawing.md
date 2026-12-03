# RFC 0001: Drawing

- Status: accepted. The fields and messages now live in ITEMS.md, the feature rules in PROTOCOL.md 6.3
- Protocol version: stays 1 (additive, see PROTOCOL.md section 12)
- Tracking: FEAT-007

## Summary

Clients can draw everything they can draw in the menu bar.

1. Custom items: the host keeps an empty spot in the row and tells the client where it is and how the row looks. The client draws there with its own window.
2. Three new item fields for what most status items need without drawing their own view: color icons, digits of equal width, and icons in menus.
3. Limits the user can loosen per app in the host's settings.
4. A `features` list in `welcome`, so a new client knows what an older host can draw.

## Motivation

An `NSStatusItem` can hold any view, at any width. Today an OMB item can only show a template icon, a title, a badge, a progress bar, a dot and a spinner. An app such as a clock with animated faces or a scrolling calendar event can't move to the row at all, so the row is less capable than the menu bar it is meant to relieve.

Custom items close that gap. The declarative fields stay for everything simpler: they need no window, work from any client (a command line tool included), and the host draws them to match the row.

## 1. Custom items

### 1.1 Asking for a spot

```json
{"type":"set","item":"clock","custom":{"width":72},
 "icon":{"symbol":"clock"},"title":"10:42"}
```

| Field | Meaning |
|---|---|
| `custom.width` | Width the client wants, in points, 1 to 400. The row's height is fixed |

`custom: null` turns the item back into a normal one. The client changes its width with another `set`.

For a custom item, the host draws nothing in the spot and gets no clicks, hovers or drops there (except the ⌘ drag in 1.3). `icon` and `title` still name the item wherever the host lists it, such as the `+N` overflow menu and the settings window. `badge`, `progress`, `dot`, `busy`, `action`, `menu`, `altMenu`, `acceptsDrop`, `flash` and `attention` don't apply.

The host MAY give the spot less width than requested (section 3). The width in `frame` is the one that counts, and the client MUST NOT draw outside it.

### 1.2 Where the spot is: `frame`

The host tells the client where its spot is, how the row looks, and when and how the spot moves:

```json
{"type":"frame","item":"clock",
 "rects":[{"x":1480,"y":874,"w":72,"h":24,"alpha":1,"appearance":"dark"}],
 "level":25,"at":98213.204,"duration":0.25,"curve":"easeOut"}
```

| Field | Meaning |
|---|---|
| `rects` | One entry per row that shows the item. A host that shows the row on every display sends one rect per display. Empty when the item isn't shown anywhere |
| `rects[].x`, `y`, `w`, `h` | The spot in screen coordinates, the same as `anchor` in `click` |
| `rects[].alpha` | 0 to 1. The row's opacity, for example while it fades out |
| `rects[].appearance` | `"light"` or `"dark"`: how the row under the spot is drawn |
| `level` | The window level of the row. The client puts its windows one level above it |
| `at` | When the move starts, as a `CACurrentMediaTime()` value, in seconds |
| `duration` | Seconds. 0 means jump |
| `curve` | `"linear"`, `"easeIn"`, `"easeOut"` or `"easeInOut"` |

`appearance` is there because the row doesn't always follow the system. Its user can pick light or dark for it, and some styles, such as one that blends into the notch, are always dark. In the menu bar, the system gives a status item's view the menu bar's appearance. A custom item's window belongs to the client, so the host has to say it.

`CACurrentMediaTime()` comes from `mach_absolute_time`, which every process on the Mac shares, so both sides can start the same animation at the same moment. A host SHOULD set `at` about 50 ms ahead of the time it sends the message, so the client gets the message before the move starts. A client that gets a `frame` after `at` has passed jumps to where the animation would be by then and finishes it from there.

A host MUST send `frame`:

- after every `set` that creates a custom item or changes `custom.width`,
- before anything moves or resizes the spot: another item changing size, items added or removed, the user reordering apps, the row moving to another display, the display layout changing,
- before the row hides or comes back, with the `alpha` it animates to (`alpha` 0 while hidden), and when it hides for a full-screen app,
- when the row's appearance changes.

The host animates its own row with the same `at`, `duration` and `curve`.

This changes PROTOCOL.md section 9, "Hiding the row ... Clients aren't told about them": a client with custom items is told, through `frame`. Clients with only normal items still aren't.

### 1.3 The client's window

These are rules for clients. The SDKs do this for the app.

- One borderless, non-activating window per rect, ignored by Mission Control and shown on all spaces, at `level + 1`, with the rect's `appearance`.
- Clicks, hovers and drops on the window go to the client.
- While ⌘ is held, the window lets mouse events through (`ignoresMouseEvents`), so a ⌘ drag reaches the host and reorders apps, as ⌘ drag does in the menu bar. `NSEvent.modifierFlags` tells the client whether ⌘ is down without any permission. The host handles a drag that starts in the spot like a drag on any other item.

### 1.4 SDK shape

Swift:

```swift
OpenMenuBarCustomItem(id: "clock", width: 72) {
    ClockFace()
}
```

With a host that has the `custom` feature, the SDK sends the `set` and keeps a window on every rect. Without one, it puts the same view in an `NSStatusItem`. The app's code is the same either way, and the view uses ordinary system colors in both places.

A Rust client draws with whatever its toolkit gives it. In Tauri that is a borderless webview window placed on each rect.

## 2. New item fields

All of them are optional. Fields left out keep their previous value and `null` clears them, as in `set` today.

| Field | Example | Meaning |
|---|---|---|
| `icon.template` | `{"png":"...","template":false}` | `false` draws the PNG in its own colors. Default `true`, as today. Size limits don't change |
| `monoDigits` | `true` | Digits in `title` all have the same width, so a changing number doesn't make the item shift |
| menu entry `icon` | `{"id":"new","title":"New","icon":{"symbol":"plus"}}` | Same shape as the item's `icon` |

## 3. Limits the user can loosen

PROTOCOL.md section 8 says "A host MAY let its user make them stricter for a given client." It becomes:

> A host MAY let its user make them stricter or looser for a given client, including no limit at all for the number of items shown and the width.

The defaults stay as they are: 2 items shown, 180 pt per app. For custom items, the default width is what the client asks for (up to 400 pt), and the user can only make it narrower.

## 4. Telling clients what the host can draw

Section 3 already says receivers ignore fields they don't know. That is why a client can't simply send new fields to an older host: the host would ignore `custom` and draw an empty item with nothing in it.

`welcome` gets a `features` list:

```json
{"type":"welcome","status":"known","features":["custom","color-icon"], ...}
```

| Feature | Covers |
|---|---|
| `custom` | `custom` and `frame` (1) |
| `color-icon` | `icon.template` (2) |
| `mono-digits` | `monoDigits` (2) |
| `menu-icon` | menu entry `icon` (2) |

- A host MUST list every feature it implements. It MAY implement any subset.
- A client SHOULD only send fields whose feature is listed. A `welcome` without `features` comes from a host that has none of them.
- A client MUST ignore feature names it doesn't know.

What the SDKs do when a feature is missing:

| Missing | SDK does |
|---|---|
| `custom` | Shows that item in its own `NSStatusItem`. The app's other items stay in the row |
| `color-icon` | Sends the icon as a template |
| any other | Leaves the field out |

Later RFCs add features the same way.

## 5. Compatibility

No message changes meaning and nothing is removed, so `v` stays 1. The four combinations:

| Client | Host | Result |
|---|---|---|
| old | old | As today |
| old | new | As today. A new host MUST lay out clients that use none of the features exactly as before |
| new | new | Everything in this RFC |
| new | old | No `features` in `welcome`, so the SDK falls back as in section 4 |

The reference implementations test all four combinations, with a copy of the last released host kept for the old-host case.

## 6. Security

A custom item lets a client put a window over the row. Any app can already open a window anywhere on the screen, so this doesn't give clients anything new (section 11 puts code that runs as the same user out of scope). The host still owns the spot's size and position, and a client that draws outside its rects only gets what any window could do.

`frame` tells a client where the row is, how it looks and when it is hidden. A client could find out as much from the window list.

## 7. Alternatives considered

| Alternative | Why not |
|---|---|
| The client renders frames and sends them as PNG | Too slow for animation, and against the `set` rate and size limits |
| Sharing a layer across processes (`CALayerHost`, `CAContext`) | Private API. Clients in the App Store couldn't use it |
| Sharing an `IOSurface` by ID | The sandbox blocks looking surfaces up by ID, and global IDs are discouraged for security |
| More fields the host draws: semantic colors, timers, small charts, ring progress, items that grow while a job runs | A custom item can draw all of these, and no app has asked for them yet. A later RFC can add any of them as a feature |
| A message from the client confirming it drew, so the host can draw `icon` and `title` when the window never shows up | A client that quits closes its connection, and the host removes its items right away. A window that fails to appear while the client runs is a bug in that client or its SDK |
| A host-drawn panel for `action:"menu"` items | Useful, but a large format to define. Left for a later RFC once apps ask for it |

## 8. Rollout

1. Merge this RFC. Move the item fields from PROTOCOL.md into a new ITEMS.md, add this RFC's features there, and update PROTOCOL.md (6.3 features, sections 8, 9 and 12).
2. Host: `features` and the fields in section 2, then custom items and `frame`, then the settings for limits.
3. Swift SDK 0.3.0: the new fields, `OpenMenuBarCustomItem` and the fallbacks. The release notes say which host features each part needs.
4. Rust SDK follows the same plan.
