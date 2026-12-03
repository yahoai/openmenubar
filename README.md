<p align="center"><img src="docs/images/icon.png" alt="OpenMenuBar icon" width="128"></p>

# OpenMenuBar

A second row under the macOS menu bar. Apps put their status items (menu bar icons) there through a small local protocol, so a full menu bar or the MacBook notch no longer hides them. Swift apps switch over by replacing `MenuBarExtra` with `OpenMenuBarExtra`.

<p align="center"><img src="docs/images/bar.png" alt="The OpenMenuBar row under the menu bar with its menu open" width="700"></p>

This repository has three parts:

- [PROTOCOL.md](PROTOCOL.md): the protocol. Anyone can write a host or a client.
- `Sources/OpenMenuBarKit`: OpenMenuBarKit, the Swift client SDK.
- `App`: OpenMenuBar, the host app that draws the row.

## Status

- OpenMenuBarKit 0.3.1 is released.
- The OpenMenuBar app 0.1.0 is released ([app-0.1.0](https://github.com/yahoai/openmenubar/releases/tag/app-0.1.0)). It needs macOS 14 or later.
- Protocol version 1 adds registration and tokens (PROTOCOL.md section 6) and starts with OpenMenuBarKit 0.2.0. Apps built with 0.1.0 speak protocol 0. The app answers them with `unsupported`, and they keep their own menu bar item until they update.

### Installing the app

With Homebrew:

```bash
brew install --cask yahoai/tap/openmenubar
```

Or download `OpenMenuBar-0.1.0.dmg` from the [release page](https://github.com/yahoai/openmenubar/releases/tag/app-0.1.0), open it and drag OpenMenuBar to Applications. The release also has `OpenMenuBar-0.1.0.zip`: unzip it and move OpenMenuBar.app to Applications.

## The app

By default the row sits under the right end of the menu bar. Click ⋯ to open Settings, where you choose the language, the bar style and its opacity, light or dark, where the row sits, which displays it follows, how it hides, and whether to check for updates.

<p align="center">
  <img src="docs/images/settings.png" alt="OpenMenuBar Settings" width="400">
  <img src="docs/images/bar-styles.png" alt="Bar styles: Menu Bar, Solid, Notch, Capsule and Glass" width="450">
</p>

<p align="center"><sub>Images from the design mockup. On macOS 26 and later, Glass uses the system's Liquid Glass.</sub></p>

## Using the SDK

Requires macOS 14 and Swift 5.9.

Add the package in Xcode (File > Add Package Dependencies) or in `Package.swift`, then depend on the `OpenMenuBarKit` product:

```swift
.package(url: "https://github.com/yahoai/openmenubar", from: "0.3.1")
```

### Replace MenuBarExtra

Change `MenuBarExtra(` to `OpenMenuBarExtra(`:

```swift
import OpenMenuBarKit
import SwiftUI

@main
struct MyApp: App {
    @AppStorage("menuBarLocation") private var location = OpenMenuBarMode.automatic

    var body: some Scene {
        OpenMenuBarExtra("My App", systemImage: "bolt", mode: location) {
            ContentView()
        }
    }
}
```

With the OpenMenuBar app running, the icon goes to its row and clicking it opens your content in a popover. Without it, you get a normal window-style `MenuBarExtra`. When the host quits, the icon moves back to the menu bar 2 seconds later.

`image:` takes an asset catalog image name (a template image works best). `isInserted:` works the same as in `MenuBarExtra`.

### Let users choose

Put the picker in your settings:

```swift
struct SettingsView: View {
    @AppStorage("menuBarLocation") private var location = OpenMenuBarMode.automatic
    // Same title as the OpenMenuBarExtra
    @ObservedObject private var bar = OpenMenuBarExtraModel.shared(id: "My App")

    var body: some View {
        Form {
            OpenMenuBarModePicker(selection: $location)
            if location == .openMenuBar && !bar.isConnected {
                Text("OpenMenuBar isn't running, so the icon is hidden.")
            }
        }
    }
}
```

| Mode | Where the icon goes |
|---|---|
| `automatic` (default) | The OpenMenuBar row while the app is running, the menu bar otherwise |
| `menuBar` | Always the menu bar |
| `openMenuBar` | Only the OpenMenuBar row. Hidden when the app isn't running |

The picker is localized in English, Korean, Japanese and Simplified Chinese.

### Draw your own item

For a view of your own, such as an animated clock face or a small chart, use `OpenMenuBarCustomItem`:

```swift
let clock = OpenMenuBarCustomItem(id: "clock", width: 86, title: "Clock", symbol: "clock") {
    ClockFace()
}
clock.start()
```

The row keeps a spot that wide, and the SDK puts a window with your view over it. The window moves, fades and switches between light and dark along with the row. While ⌘ is held it lets the mouse through, so users can ⌘-drag to reorder apps as in the menu bar. When no host is running, or the host is too old to draw custom items, the same view goes into an `NSStatusItem`. `makeView:` takes an AppKit view instead of SwiftUI content, and it's called once per display, so return a new view each time.

If your app already manages its own status item, create the custom item with `mode: .openMenuBar` so the SDK doesn't add another one, and remove yours while `isInRow` is `true` (`onRowChange` tells you when it changes).

Keep a reference to the item while it should show. It has its own connection to the host, so don't use it next to `OpenMenuBarExtra` in the same app.

### Without SwiftUI

`OpenMenuBar` is the client underneath. Use it on the main thread:

```swift
let bar = OpenMenuBar()
bar.set(OpenMenuBarItem(id: "status", symbol: "bolt", title: "On", menu: [
    .item(id: "toggle", title: "Turn Off"),
    .separator,
    .item(id: "quit", title: "Quit", key: "⌘Q"),
]))
bar.onMenu = { itemID, menuID in /* handle the menu choice */ }
bar.onShowsMenuBarIconChange = { shows in statusItem.isVisible = shows }
bar.start()
```

The host draws the menu. To show your own window instead, use `action: .event` and handle `onClick`, which gives you the item's frame on screen.

`OpenMenuBarItem` also takes `iconTemplate: false` to draw a PNG icon in its own colors and `monoDigits: true` so changing numbers don't make the item shift, and menu entries take a `symbol`. The SDK only sends these to hosts that support them ([ITEMS.md](ITEMS.md) lists them).

The first time your app connects, OpenMenuBar asks the user to allow it and gives the SDK a token, which it keeps in your app's keychain. After that, the host and your app check each other with that token. If the host can't prove it has the token (it was reinstalled, or it isn't the real host), the SDK stops connecting, sets `isHostUntrusted` and falls back to the menu bar. Offer your users a way to call `registerAgain()`, which drops the token and asks the host to allow your app again.

## Other languages

Clients talk to the host over TCP on `127.0.0.1`, ports 47621 to 47625, one JSON object per line. [PROTOCOL.md](PROTOCOL.md) covers connecting and messages, and [ITEMS.md](ITEMS.md) what an item can show.

## Changes and releases

See [CHANGELOG.md](CHANGELOG.md) and [RELEASING.md](RELEASING.md).

## License

The code is licensed under [Apache-2.0](LICENSE). [PROTOCOL.md](PROTOCOL.md) is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
