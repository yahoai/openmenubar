# OpenMenuBar Protocol

Version 1. Short name: OMB.

OpenMenuBar is a second row under the macOS menu bar. Apps show their status items there by talking to a **host** over a small local protocol, instead of adding another `NSStatusItem` to a menu bar that is already full or cut by the notch.

This document is the protocol: how clients and hosts find each other, connect and exchange messages. What an item can show is in [ITEMS.md](ITEMS.md), which grows through features (6.3) without changing the protocol. Anyone can write a host or a client. This repository has the reference implementations: the OpenMenuBar app (host) and the OpenMenuBarKit Swift package (client SDK).

The key words MUST, MUST NOT, SHOULD, SHOULD NOT and MAY are used as described in [RFC 2119](https://www.rfc-editor.org/rfc/rfc2119).

## 1. Roles

- Host: the app that draws the row. At most one host runs per user session.
- Client: an app that shows items through the host.

Clients talk only to the host. No message is addressed to another client. An item belongs to the connection that created it, and events for that item go to that connection only.

```
 App A ──┐
 App B ──┼── TCP 127.0.0.1:<candidate port> ── host ── the row on screen
 App C ──┘
```

## 2. Fixed names

Names that every implementation has to share start with `openmenubar` and carry no company or personal prefix. Bundle IDs of hosts and clients are up to their authors.

| Name | Used for |
|---|---|
| `47621` to `47625` | Candidate TCP ports (4.1) |
| `openmenubar.host.ready` | Distributed notification a host posts when it starts listening (4.2) |
| `openmenubar-host` | URL scheme every host registers (4.4) |

## 3. Transport

- TCP over loopback. A host MUST bind to `127.0.0.1` only.
- Messages are NDJSON: one UTF-8 JSON object per line, ending with `\n`.
- A line MUST NOT be longer than 64 KiB. A host MUST close a connection that sends a longer line, or a line that is not a JSON object.
- Every message has a string field `type`. Receivers MUST ignore fields they don't know.
- There is no keepalive. When a client process exits, the kernel closes its socket and the host removes its items.

Why loopback TCP: a sandboxed app can't look up another team's XPC service without a temporary-exception entitlement, can't reach a Unix socket outside its container, and loses `userInfo` on distributed notifications. Loopback TCP only needs `com.apple.security.network.client`, which most apps already have. Web pages can't open raw TCP sockets, so a browser can't speak this protocol.

## 4. Finding the host

### 4.1 Candidate ports

The host listens on one of five candidate ports, 47621 to 47625. Other programs may already use some of them, so neither side can assume 47621.

A client MUST look for the host by trying the candidates in order: connect, send `hello`, wait for `welcome`. If the connection is refused, or no `welcome` arrives within 500 ms, the client MUST close that connection and try the next port. If no candidate answers, the client SHOULD try again later with backoff, for example starting at 1 second and doubling up to 30 seconds.

### 4.2 Ready signal

After it starts listening, a host MUST post the distributed notification `openmenubar.host.ready` with no `userInfo`, delivered immediately. A client that isn't connected SHOULD start looking for the host (4.1) as soon as it gets the notification, without waiting for its backoff timer.

The notification carries no port because sandboxed receivers would lose the payload anyway.

### 4.3 One host at a time

Two hosts would draw two rows and split the clients between them. Before it binds, a starting host MUST probe every candidate port:

1. Connect. If the connection is refused, the port is free.
2. Otherwise send `{"type":"probe","v":1}` and wait up to 500 ms for one line.
3. A host that receives `probe` MUST answer with a `host` message and close the connection, whatever the probe's `v`. It MUST NOT treat the prober as a client.

```json
{"type":"host","name":"OpenMenuBar","version":"0.1.0","versions":[1]}
```

If any port answers with `host`, the starting host MUST NOT bind. It SHOULD tell the user which host is already running, then exit. Otherwise it binds the first free candidate. A port that accepts the connection but doesn't answer belongs to some other program and is skipped. If no candidate is free, the host MUST tell the user and exit.

### 4.4 Installed hosts

Every host MUST register the URL scheme `openmenubar-host` in its `Info.plist`. Launch Services can then list all installed hosts, running or not, for example with `NSWorkspace.urlsForApplications(toOpen:)`.

- A host SHOULD check for other installed hosts and tell the user that only one can run at a time.
- A client MAY use the scheme to find out whether any host is installed, and MAY open `openmenubar-host:` to launch the user's default host.
- Opening the URL MUST NOT do anything beyond launching or activating the host.

## 5. Identifying clients

A host MUST NOT trust a name or bundle ID that a client sends. It identifies the peer itself:

1. Find the process on the other end of the TCP connection. On macOS this means matching the socket's ports through libproc, the way `lsof` does.
2. If that process runs as a different user than the host, close the connection.
3. Check its code signature and read the signing identifier (the bundle ID), the Team ID and the cdhash.
4. The **registration key** is bundle ID + Team ID. An unsigned or ad-hoc signed client uses its cdhash in place of the Team ID. Such a client has to register again after every build, and the host SHOULD mark it as unsigned.

The host SHOULD check the signature of the running code, as the kernel validated it, rather than the files on disk. An app that was updated or rebuilt on disk while it runs still runs its old, validly signed code, and a check against the disk would reject it until it restarts.

Names and icons the host shows for a client (in the row, in tooltips, in permission prompts) MUST come from the client's bundle as the host finds it from the process, never from the client's messages. A new version, name, path or icon does not change the registration key.

## 6. Handshake

A client opens every connection with `hello`:

```json
{"type":"hello","v":1,"sdk":"swift/0.2.0","nonce":"<16 random bytes, base64>"}
```

`welcome` carries `nonce` and `proof` only when `status` is `known`.

The host answers with `welcome`:

```json
{"type":"welcome","status":"known",
 "host":{"name":"OpenMenuBar","version":"0.1.0"},
 "features":["color-icon","mono-digits"],
 "app":{"bundleId":"com.example.app","teamId":"ABCDE12345","name":"Example"},
 "nonce":"<16 random bytes, base64>",
 "proof":"<base64>"}
```

| `status` | Meaning |
|---|---|
| `known` | The registration key is allowed and has a token. Continue with 6.2. |
| `pending` | First time this key connects. The host is asking the user (6.1). |
| `denied` | The user refused this client. The host closes the connection. |
| `unsupported` | The host doesn't speak `hello.v`. The message also lists `versions`, and the host closes the connection. |

Before it sends `ready`, a host MUST accept only `hello` and `auth`, and MUST close the connection on anything else. A host MUST close a connection whose `hello` has no `nonce` of exactly 16 bytes. A client MUST NOT accept `registered` or `ready` out of the order below, for example `ready` right after a `known` welcome whose proof it hasn't checked.

### 6.1 First connection

1. The host asks the user whether to allow the client, showing the verified name and Team ID.
2. If the user allows it, the host creates a token (32 random bytes), stores it for the registration key, and sends `{"type":"registered","token":"<base64>"}`, then `{"type":"ready"}`. If the user refuses, the host closes the connection.
3. The client stores the token in its own keychain, for its registration key.

The host SHOULD remember both answers, so a denied client isn't asked again, and SHOULD let the user change them later. The token goes over the wire only this once. A host creates the token only when it can send it: if the client is gone by the time the user answers, or the user allows a client later in the host's settings, the host answers that client's next `hello` with `pending` and registers it right away, without asking again.

### 6.2 Later connections

Both sides prove they know the token without sending it:

- In `welcome`, the host sends `proof = HMAC-SHA256(token, "host" + clientNonce + hostNonce)`.
- The client checks it, then sends `{"type":"auth","proof": HMAC-SHA256(token, "app" + hostNonce + clientNonce)}`.
- The host checks that and sends `{"type":"ready"}`. If the proof is wrong, the host closes the connection.

The HMAC key is the 32 raw token bytes. The message is the ASCII label (`host` or `app`) followed by the raw bytes of the two nonces, not their base64 text. `proof` is the base64 of the 32-byte HMAC. Both sides SHOULD compare proofs in constant time.

If the host's proof is wrong, or a client that holds a token gets `pending`, the client MUST NOT register again on its own. It SHOULD fall back to its own status item, and register again only when its user asks for it. A host that lost its tokens looks exactly like a fake host to the client. A token stored for another registration key, such as one from an earlier build of an unsigned client, doesn't count as holding a token.

A client that has no token and gets `known` can't answer. It SHOULD close the connection and fall back to its own status item. To register it again, the user removes it in the host's settings.

### 6.3 Features

`welcome` lists the item features the host implements, from [ITEMS.md](ITEMS.md) section 1.

- A host MUST list every feature it implements and MAY implement any subset.
- A client SHOULD only send the fields and messages of features the host listed. A `welcome` without `features` comes from a host that implements none.
- A client MUST ignore feature names it doesn't know.

A host that doesn't know a field ignores it (section 3), so a client that sent one anyway would get an item drawn without it. For a custom item, that is an empty item.

## 7. Messages

### 7.1 Client to host

**`set`** creates or updates an item. Fields left out keep their previous value. `null` clears a field.

```json
{"type":"set","item":"main","icon":{"symbol":"bubble.left"},"title":"3 sessions"}
```

`item` is the item ID, unique within the connection, 1 to 32 characters. The other fields are in [ITEMS.md](ITEMS.md).

**`remove`** deletes an item: `{"type":"remove","item":"main"}`

**`flash`** shows a short text on the item for a moment: `{"type":"flash","item":"main","text":"1 new comment"}`

**`attention`** makes the item blink: `{"type":"attention","item":"main"}`

Features in ITEMS.md may add messages in both directions, such as `frame` for custom items. A host MUST answer an unknown `type` with `error` (code `unknown-type`) and otherwise ignore the message.

### 7.2 Host to client

**`click`** is sent when the user clicks an item whose `action` is `"event"`, or right-clicks an item that has no `altMenu`.

```json
{"type":"click","item":"main","button":"left","modifiers":["option"],
 "anchor":{"x":1480,"y":874,"w":64,"h":24}}
```

`anchor` is the item's frame in screen coordinates: AppKit global coordinates, in points, with the origin at the bottom left of the main screen. The client shows its window right below it.

**`menu`** is sent when the user picks a menu entry: `{"type":"menu","item":"main","id":"new"}`

**`drop`** is sent when files are dropped on an item: `{"type":"drop","item":"main","paths":["/Users/me/a.png"]}`

**`error`** reports a broken limit or a bad message: `{"type":"error","code":"rate","message":"..."}`

| `code` | Sent when |
|---|---|
| `unknown-type` | The message `type` is unknown |
| `unknown-item` | `flash` or `attention` names an item that doesn't exist |
| `icon` | A PNG icon is not a PNG, or is over the size limit. The icon is ignored |
| `items` | The client already has the maximum number of items. The new item is ignored |
| `rate` | A `flash` or `attention` came too soon after the previous one and was ignored |

A client MUST accept codes it doesn't know.

A client MUST ignore an unknown `type`.

## 8. Limits

A host MUST enforce these limits for every client, unless its user changes them. A host MAY let its user make them stricter or looser for a given client, including no limit on the number of items shown or on the width.

| What | Limit | When exceeded |
|---|---|---|
| Items per client | 2 shown, 16 kept | The rest fold into a `+N` entry. Past 16, `error` and the item is ignored |
| Width per client | 180 pt for all its items. A custom item gets the width it asks for, up to 400 pt (ITEMS.md 6.1) | Titles are truncated |
| `title` | 64 characters | Truncated |
| PNG icon | 8 KiB, up to 64 x 64 px | `error`, icon ignored |
| `set` rate | 4 per second per item | Coalesced, the last value wins |
| `flash` | Shown up to 4 seconds, once per 10 seconds | Ignored |
| `attention` | 3 blinks, once per 30 seconds | Ignored |
| Menus | 50 entries, submenus 2 levels deep | Cut |
| Line size | 64 KiB | Connection closed |

## 9. Lifecycle

- One connection per registration key. When the same client connects again, the host closes the older connection.
- When a connection closes, the host removes that client's items right away.
- After reconnecting, a client MUST send its whole state again, a `set` for every item.
- Hiding the row, full-screen spaces and similar things are the host's business. Clients aren't told about them, except through a feature that says so (custom items, ITEMS.md 6.2).

## 10. Client behavior

These are recommendations for clients and SDKs.

- A client SHOULD show its own `NSStatusItem` while it isn't connected to a host. A short grace period, around 2 seconds, avoids a flicker when the host restarts. When the app has just started and no candidate port answers, the client SHOULD show it without waiting.
- A client SHOULD let its user choose where its icon goes: automatic (the host if one is running, otherwise the menu bar), always the menu bar, or the host only.
- A client MUST NOT leave the app with no icon anywhere. In "host only", it SHOULD still show its `NSStatusItem` when the app starts without a host, when the user opens the app again while no host is connected, and when no host is installed or the host refuses it, each until a host connects.

## 11. Security considerations

| Threat | Mitigation |
|---|---|
| Client A changes client B's items or receives its events | No message can address another client. Items and events belong to one connection |
| A client pretends to be another app | The host reads names and bundle IDs from code signatures, never from the client |
| An unknown app takes a place in the row | The user has to allow every new registration key |
| An app of another user account on the same Mac | The host closes connections from other users |
| A web page | Browsers can't open raw TCP sockets. An HTTP request fails at the first line |
| A fake host on a candidate port | Registered clients catch it with `proof`. The first registration can't be checked (trust on first use) |
| A client floods the host | The limits in section 8 |

Out of scope: malicious code that already runs as the same user. No macOS IPC can stop it, and it can do far worse than draw a fake item.

## 12. Versioning and changes

- `v` is an integer. Additive changes, such as new optional fields or new message types that can be ignored, keep the version. Anything else needs a new version, including any change to the handshake.
- New item features (ITEMS.md section 7) are additive and never change `v`.
- A host SHOULD keep accepting the previous version for at least one release after it adds a new one, so clients have time to update. When it drops a version, it MUST answer that version's `hello` with `unsupported` and the versions it speaks, never by closing silently.
- A client that gets `unsupported` SHOULD fall back to its own status item and stop retrying until the host changes, for example on the next ready signal (4.2).

| `v` | Changes | First SDK |
|---|---|---|
| 0 | First version. No tokens, `hello` has no `nonce`. No longer accepted: hosts answer `unsupported`. | 0.1.0 |
| 1 | Registration, tokens and the HMAC check (section 6). Later: `features` in `welcome` (6.3). | 0.2.0 |
- To change the protocol, open a pull request that adds a proposal under `docs/rfcs/`. The version only changes through a merged proposal.

## 13. Open questions

1. Sandboxed clients can't open the paths in `drop`. The protocol may need a different way to pass files.
2. First registration is trust on first use. A client could also check the host's code signature, if that turns out to work from inside the sandbox.

## License

This document is licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The code in this repository is licensed under Apache-2.0 (see [LICENSE](LICENSE)).
