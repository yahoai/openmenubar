# Releasing

This repository ships two things on separate schedules:

| | SDK (OpenMenuBarKit) | App (OpenMenuBar host) |
|---|---|---|
| Tag | `X.Y.Z` | `app-X.Y.Z` |
| Version lives in | `Sources/OpenMenuBarKit/OpenMenuBarKitVersion.swift` | `MARKETING_VERSION` in `project.yml` |
| Notes | `## SDK` in `CHANGELOG.md` | `## App` in `CHANGELOG.md` |
| Script | `scripts/release-sdk.sh` | `scripts/release-app.sh` |
| Delivered through | Swift Package Manager (git tag) | GitHub Release zip and dmg, Homebrew cask |

SwiftPM only treats plain `X.Y.Z` tags as versions, so it never sees the `app-` tags.

## Branches

- Work happens on `develop`. Commit and push there.
- `main` only moves at a release, so it always matches the latest released SDK or app, and the README on GitHub describes what users can install.
- Tags are made on `main` only. The release scripts stop when you're not on `main` or `main` isn't pushed.

To release, finish the version and notes on `develop`, then bring `main` up to it:

```bash
git checkout main
git merge --ff-only develop
git push origin main
scripts/release-sdk.sh X.Y.Z   # or scripts/release-app.sh X.Y.Z
git checkout develop
```

`--ff-only` keeps the two branches on the same commits. If it fails, `main` got a commit that isn't on `develop`: merge `main` into `develop` first.

## Version numbers

Both follow [Semantic Versioning](https://semver.org).

- While the SDK is `0.x.y`, a protocol version change (PROTOCOL.md section 12) or a breaking change to the SDK's public API bumps the minor version, as in `0.1.0` to `0.2.0`. Fixes and additive changes bump the patch version.
- From `1.0.0` on, those breaking changes bump the major version instead.
- Which SDK speaks which protocol version is listed in the table in PROTOCOL.md section 12.
- The app's version is independent of the SDK. Its release notes say which protocol versions it speaks.

## Compatibility

Apps built with an older SDK keep running on users' Macs long after a new host ships. Before changing the protocol or the host:

- Can the change be additive (an optional field, a message type others can ignore)? Then keep `v`.
- If not, bump `v` in PROTOCOL.md section 12 and add a row to its version table. Release the SDK for the new version before the app.
- Keep the previous version working in the host for at least one release. When a version is dropped, the host answers `unsupported` with the versions it speaks, so old apps fall back to their own status item instead of failing silently.
- Say in the app's release notes which versions it accepts and which SDK apps need.

## Releasing the SDK

1. Set `OpenMenuBarKitVersion.current` to the new version.
2. Move the `### Unreleased` notes under `## SDK` into a new `### X.Y.Z` heading.
3. Commit on `develop`, then fast-forward `main` to it and push (see Branches).
4. Run `scripts/release-sdk.sh X.Y.Z --dry-run`, then `scripts/release-sdk.sh X.Y.Z`.

The script checks the branch, a clean tree, the version constant and the changelog, builds in release mode and lints with `--strict`. Then it tags, pushes the tag and creates the GitHub release.

### SDK release notes

Every SDK version under `## SDK` in `CHANGELOG.md` uses the same shape, so developers can tell at a glance whether they need to do anything:

```markdown
### X.Y.Z

Needs: protocol v1. On older hosts: everything works; `timer` falls back to the SDK updating the title.

#### Added
#### Changed
#### Deprecated
#### Removed
#### Fixed

#### Upgrading
Nothing to change from 0.2.0.
```

- `Needs:` and `#### Upgrading` are required; the script stops without them. Leave out the other headings when they're empty.
- `Needs:` names the protocol version and says what happens on a host that's older than this SDK.
- `#### Upgrading` says what to change in code coming from the previous version, with a before and after snippet when an API changed. When nothing changes, say so.
- Don't remove or rename a public API in the same release that replaces it. Mark the old one `@available(*, deprecated, renamed: "...")` and remove it in a later minor release, so apps get a build warning first.

Apps depend on it with:

```swift
.package(url: "https://github.com/yahoai/openmenubar", from: "X.Y.Z")
```

or in an XcodeGen `project.yml`:

```yaml
packages:
  OpenMenuBarKit:
    url: https://github.com/yahoai/openmenubar
    from: X.Y.Z
```

## Releasing the app

1. Set `MARKETING_VERSION` in `project.yml` and bump `CURRENT_PROJECT_VERSION`.
2. Move the `### Unreleased` notes under `## App` into a new `### X.Y.Z` heading.
3. Commit on `develop`, then fast-forward `main` to it and push (see Branches).
4. Run `scripts/release-app.sh X.Y.Z --dry-run`, then `scripts/release-app.sh X.Y.Z`.

The script archives a Release build, signs it with Developer ID (hardened runtime, secure timestamp), notarizes and staples it, packages it, tags `app-X.Y.Z`, publishes the GitHub release with the packages, and writes the Homebrew cask from `packaging/openmenubar.rb.template`.

The app updates itself with [Sparkle](https://sparkle-project.org). Its feed (`SUFeedURL` in `App/Info.plist`) is `openmenubar-appcast.xml` in the tap. When the release has a zip, the script signs it with the Sparkle key and writes the feed with this version only, and pushes it to the tap with the cask. Until the feed is pushed, installed apps don't see the release.

### Choosing formats

Without `--formats` the script asks which ones to ship. Press Enter for all of them.

| Format | What users get |
|---|---|
| `zip` | `OpenMenuBar-X.Y.Z.zip` on the GitHub release |
| `dmg` | `OpenMenuBar-X.Y.Z.dmg` with a shortcut to Applications. The dmg is signed and notarized too |
| `brew` | The Homebrew cask. It downloads the zip, so choosing `brew` also ships `zip` |

```bash
scripts/release-app.sh 0.2.0 --formats dmg            # dmg only
scripts/release-app.sh 0.2.0 --formats zip,brew       # what earlier releases shipped
scripts/release-app.sh 0.2.0 --formats dmg --local    # notarized dmg in build/release-app/, nothing published
```

`--local` builds, notarizes and packages, but doesn't tag, publish or push the cask. Use it to hand someone a build or to upload the dmg somewhere else. `--dry-run` skips notarization as well.

### One-time setup

Signing and notarization settings go in `scripts/release.local.env`, which git ignores:

```bash
SIGN_IDENTITY="<SHA-1 of the Developer ID Application identity>"
NOTARY_KEY="/path/to/AuthKey_XXXXXXXXXX.p8"
NOTARY_KEY_ID="XXXXXXXXXX"
NOTARY_ISSUER="<issuer UUID>"
TAP_DIR="/path/to/homebrew-tap"   # optional
```

Use the identity's SHA-1 from `security find-identity -v -p codesigning`, not its name. Two certificates can share a name.

The Sparkle EdDSA private key lives in the login keychain. Its public key is `SUPublicEDKey` in `App/Info.plist`. After the first build resolves Sparkle, the tools are in `build/release-app/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/`:

```bash
generate_keys -p              # print the public key of the key in the keychain
generate_keys -x sparkle.key  # back it up somewhere safe
generate_keys -f sparkle.key  # restore it on another Mac
```

Losing the key means installed apps can't verify new updates and users have to download a new version by hand.

With `TAP_DIR` set, the script commits the cask to that clone of the tap and pushes it. Without it, the script leaves the cask in `build/release-app/` for you to copy.

Users install with:

```bash
brew install --cask yahoai/tap/openmenubar
```
