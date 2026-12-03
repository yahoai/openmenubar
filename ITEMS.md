# OpenMenuBar Items

What an item can show and how. [PROTOCOL.md](PROTOCOL.md) covers how clients and hosts connect and talk; this document covers what goes into an item.

Items grow through **features**. A host lists the features it implements in `welcome` (PROTOCOL.md 6.3), and a client only uses the fields and messages of features the host listed. Adding a feature never changes the protocol version.

The key words MUST, MUST NOT, SHOULD, SHOULD NOT and MAY are used as described in [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119).

## 1. Features

| Feature | Section | Fallback in the SDKs when a host doesn't list it |
|---|---|---|
| (none) | 2. Basic fields, which every host draws | |
| `color-icon` | 3 | The icon is sent as a template |
| `mono-digits` | 4 | Left out |
| `menu-icon` | 5 | Left out |
| `custom` | 6 | The item goes to the client's own `NSStatusItem`, with the same view |

## 2. Basic fields

`set` creates or updates an item (PROTOCOL.md 7.1). Fields left out keep their previous value. `null` clears a field.

```json
{"type":"set","item":"main",
 "icon":{"symbol":"bubble.left"},
 "title":"3 sessions",
 "tooltip":"3 open sessions",
 "badge":"2",
 "progress":0.42,
 "dot":"on",
 "busy":false,
 "action":"menu",
 "menu":[{"header":"Sessions"},
         {"id":"new","title":"New Session","key":"⌘N"},
         {"id":"recent","title":"Recent","submenu":[{"id":"r1","title":"project-a"}]},
         {"separator":true},
         {"id":"notify","title":"Notifications","checked":true},
         {"id":"sync","title":"Syncing","enabled":false}],
 "altMenu":[{"id":"close-all","title":"Close All Sessions"}],
 "acceptsDrop":false}
```

| Field | Meaning |
|---|---|
| `icon` | `{"symbol":"<SF Symbol name>"}` or `{"png":"<base64>"}`. A PNG is drawn as a template image: only its alpha is used, so it matches light and dark mode |
| `title` | Text next to the icon |
| `tooltip` | Shown on hover |
| `badge` | Up to 3 characters, such as `"2"` or `"99+"` |
| `progress` | 0 to 1, or `null` to hide |
| `dot` | `"on"`, `"off"` or `null` |
| `busy` | Shows an activity indicator |
| `action` | `"menu"`: on click the host shows `menu`. `"event"`: the host sends `click` and the client shows its own window |
| `menu`, `altMenu` | Menus for left and right click. The host MAY add its own entries at the end of `altMenu`, such as hiding the item |
| `acceptsDrop` | Whether the item accepts dropped files |

A menu entry is one of:
- `{"id","title","key","checked","enabled","submenu"}`, where `key` is only a label such as `"⌘N"` and `submenu` is another list of entries
- `{"header":"<text>"}`
- `{"separator":true}`

Size limits for titles, icons and menus are in PROTOCOL.md section 8.

## 3. Color icons (`color-icon`)

```json
{"icon":{"png":"<base64>","template":false}}
```

`template: false` draws the PNG in its own colors. Leaving it out, or `true`, draws it as a template as in section 2. The PNG size limits don't change. SF Symbols are always drawn as templates.

## 4. Digits of equal width (`mono-digits`)

```json
{"title":"12:05","monoDigits":true}
```

All digits in `title` get the same width, so a number that changes doesn't make the item shift.

## 5. Menu icons (`menu-icon`)

```json
{"id":"new","title":"New Session","icon":{"symbol":"plus"}}
```

A menu entry can have an `icon` of the same shape as the item's, including `template` when the host lists `color-icon`. A host that can't use an entry's icon (not a PNG, over the size limit) leaves it out and shows the entry without it.

## 6. Custom items (`custom`)

The host keeps an empty spot in the row and tells the client where it is. The client draws there with its own window, anything it could draw in an `NSStatusItem`.

### 6.1 Asking for a spot

```json
{"type":"set","item":"clock","custom":{"width":72},
 "icon":{"symbol":"clock"},"title":"10:42"}
```

| Field | Meaning |
|---|---|
| `custom.width` | Width the client wants, in points, 1 to 400. The row's height is fixed |

`custom: null` turns the item back into a normal one. The client changes its width with another `set`.

For a custom item, the host draws nothing in the spot and gets no clicks, hovers or drops there (except the ⌘ drag in 6.3). `icon` and `title` still name the item wherever the host lists it, such as the `+N` overflow menu and the settings window. `badge`, `progress`, `dot`, `busy`, `action`, `menu`, `altMenu`, `acceptsDrop`, `flash` and `attention` don't apply.

By default the spot is as wide as requested. The user can make it narrower (PROTOCOL.md section 8). The width in `frame` is the one that counts, and the client MUST NOT draw outside it.

### 6.2 Where the spot is: `frame`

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

`CACurrentMediaTime()` comes from `mach_absolute_time`, which every process on the Mac shares, so both sides can start the same animation at the same moment. When the spot animates, a host SHOULD set `at` about 50 ms ahead of the time it sends the message, so the client gets the message before the move starts. For a jump (`duration` 0) the host MAY set `at` to the current time rather than hold the row back. A client that gets a `frame` after `at` has passed jumps to where the animation would be by then and finishes it from there.

A host MUST send `frame`:

- after every `set` that creates a custom item or changes `custom.width`,
- before anything moves or resizes the spot: another item changing size, items added or removed, the user reordering apps, the row moving to another display, the display layout changing,
- before the row hides or comes back, with the `alpha` it animates to (`alpha` 0 while hidden), and when it hides for a full-screen app,
- when the row's appearance changes.

The host animates its own row with the same `at`, `duration` and `curve`.

### 6.3 The client's window

These are rules for clients. The SDKs do this for the app.

- One borderless, non-activating window per rect, ignored by Mission Control and shown on all spaces, at `level + 1`, with the rect's `appearance`.
- Clicks, hovers and drops on the window go to the client.
- While ⌘ is held, the window lets mouse events through (`ignoresMouseEvents`), so a ⌘ drag reaches the host and reorders apps, as ⌘ drag does in the menu bar. `NSEvent.modifierFlags` tells the client whether ⌘ is down without any permission. The host handles a drag that starts in the spot like a drag on any other item.

A custom item lets a client put a window over the row. Any app can already open a window anywhere on the screen, so this gives clients nothing new (PROTOCOL.md section 11).

## 7. Adding a feature

Open a pull request with a proposal under `docs/rfcs/`, as for any protocol change (PROTOCOL.md section 12). A new feature needs:

- a name, lowercase with hyphens,
- the fields and messages it adds, all of which an older host or client can ignore,
- what a client does when a host doesn't list it, for the table in section 1.
