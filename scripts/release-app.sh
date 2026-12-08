#!/bin/bash
# Release the OpenMenuBar app. See RELEASING.md.
# archive -> Developer ID sign -> notarize -> staple -> package (zip, dmg) -> tag app-X.Y.Z
# -> GitHub Release with the packages -> Homebrew cask and Sparkle appcast.
#
# Usage: scripts/release-app.sh <version> [--formats zip,dmg,brew] [--local] [--dry-run]
#   --formats  what to ship, comma separated. Asked interactively when omitted (Enter = all).
#                zip   OpenMenuBar-X.Y.Z.zip on the GitHub release
#                dmg   OpenMenuBar-X.Y.Z.dmg (drag to Applications), signed and notarized
#                brew  Homebrew cask; it downloads the zip, so brew adds zip
#   --local    build, notarize and package, but don't tag, publish or push the cask.
#              Files stay in build/release-app/.
#   --dry-run  build, sign and package without notarizing; nothing is tagged or published.
#
# Signing and notary settings come from the environment or scripts/release.local.env (not in git):
#   SIGN_IDENTITY   SHA-1 of the "Developer ID Application" identity
#   NOTARY_KEY      path to the App Store Connect API key (.p8)
#   NOTARY_KEY_ID, NOTARY_ISSUER
#   TAP_DIR         optional local clone of the Homebrew tap; the cask and the appcast are written and pushed there
# The appcast is signed with the Sparkle EdDSA key in the login keychain (see RELEASING.md).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/release-common.sh"
cd "$ROOT"
[[ -f scripts/release.local.env ]] && source scripts/release.local.env

KEYCHAIN_TIMEOUT="${KEYCHAIN_TIMEOUT:-120}"
tmo() { perl -e 'alarm shift; exec @ARGV' "$KEYCHAIN_TIMEOUT" "$@"; }

ALL_FORMATS="zip,dmg,brew"
VERSION=""; DRY=0; LOCAL=0; FORMATS=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run)   DRY=1; shift ;;
    --local)     LOCAL=1; shift ;;
    --formats)   FORMATS="${2:-}"; shift 2 ;;
    --formats=*) FORMATS="${1#*=}"; shift ;;
    -h|--help)   sed -n '2,20p' "${BASH_SOURCE[0]}"; exit 0 ;;
    -*)          die "unknown option: $1" ;;
    *)           [[ -z "$VERSION" ]] || die "unexpected argument: $1"; VERSION="$1"; shift ;;
  esac
done
check_semver "$VERSION"

if [[ -z "$FORMATS" ]]; then
  if [[ -t 0 ]]; then
    echo "Formats: zip (GitHub download), dmg (drag to Applications), brew (Homebrew cask, adds zip)"
    read -r -p "Ship which? [$ALL_FORMATS] " FORMATS
  fi
  FORMATS="${FORMATS:-$ALL_FORMATS}"
fi
FORMATS=",${FORMATS// /},"
for f in ${FORMATS//,/ }; do
  [[ ",$ALL_FORMATS," == *",$f,"* ]] || die "unknown format: $f (choose from $ALL_FORMATS)"
done
has() { [[ "$FORMATS" == *",$1,"* ]]; }
[[ -n "${FORMATS//,/}" ]] || die "no formats chosen"
if has brew && ! has zip; then FORMATS="${FORMATS}zip,"; echo "brew downloads the zip, so zip is added"; fi
PUBLISH=$(( DRY == 0 && LOCAL == 0 ))

TAG="app-$VERSION"
WORK="$ROOT/build/release-app"
APP="$WORK/OpenMenuBar.xcarchive/Products/Applications/OpenMenuBar.app"
ZIP="$WORK/OpenMenuBar-$VERSION.zip"
DMG="$WORK/OpenMenuBar-$VERSION.dmg"
APPCAST="$WORK/openmenubar-appcast.xml"
SPARKLE_BIN="$WORK/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin"

notarize() { # <file> : submit to Apple and wait for the result
  xcrun notarytool submit "$1" --wait --key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER"
}

step "Preflight (tag $TAG, formats ${FORMATS:1:${#FORMATS}-2})"
check_git "$TAG" $(( PUBLISH == 0 ))
grep -q "MARKETING_VERSION: \"$VERSION\"" project.yml || die "MARKETING_VERSION in project.yml is not \"$VERSION\""
NOTES="$(changelog_notes App "$VERSION")"
[[ -n "$NOTES" ]] || die "CHANGELOG.md has no '### $VERSION' notes under '## App'"
[[ -n "${SIGN_IDENTITY:-}" ]] || die "SIGN_IDENTITY is not set (see scripts/release.local.env)"
tmo security find-identity -v -p codesigning | grep -q "$SIGN_IDENTITY" || die "identity $SIGN_IDENTITY not in keychain"
if [[ $DRY -eq 0 ]]; then
  [[ -f "${NOTARY_KEY:-}" && -n "${NOTARY_KEY_ID:-}" && -n "${NOTARY_ISSUER:-}" ]] \
    || die "NOTARY_KEY, NOTARY_KEY_ID and NOTARY_ISSUER are required"
fi

step "Archive (unsigned)"
rm -rf "$WORK"; mkdir -p "$WORK"
xcodegen generate -q
xcodebuild archive -project OpenMenuBar.xcodeproj -scheme OpenMenuBar -configuration Release \
  -archivePath "$WORK/OpenMenuBar.xcarchive" -derivedDataPath "$WORK/DerivedData" \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO > "$WORK/xcodebuild.log" 2>&1 \
  || { tail -40 "$WORK/xcodebuild.log" >&2; die "xcodebuild failed (log: $WORK/xcodebuild.log)"; }
BUILT="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
[[ "$BUILT" == "$VERSION" ]] || die "built version $BUILT != $VERSION"

step "Sign with Developer ID (hardened runtime, timestamp)"
# Sparkle's helpers first, inside out, keeping their entitlements. Then the app.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
for code in "$SPARKLE"/Versions/B/XPCServices/*.xpc "$SPARKLE/Versions/B/Autoupdate" \
            "$SPARKLE/Versions/B/Updater.app" "$SPARKLE"; do
  tmo codesign --force --timestamp --options runtime --preserve-metadata=entitlements --sign "$SIGN_IDENTITY" "$code"
done
tmo codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

if [[ $DRY -eq 0 ]]; then
  step "Notarize and staple the app"
  ditto -c -k --keepParent "$APP" "$WORK/notarize.zip"
  notarize "$WORK/notarize.zip"
  xcrun stapler staple "$APP"
  spctl -a -vv "$APP"
fi

ASSETS=()
if has zip; then
  step "Zip"
  ditto -c -k --keepParent "$APP" "$ZIP"
  ASSETS+=("$ZIP")

  step "Sparkle appcast"
  BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Contents/Info.plist")"
  SIGNATURE="$(tmo "$SPARKLE_BIN/sign_update" "$ZIP")" || die "sign_update failed (Sparkle key in the keychain?)"
  cat > "$APPCAST" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>OpenMenuBar</title>
    <item>
      <title>OpenMenuBar $VERSION</title>
      <link>https://github.com/$REPO/releases/tag/$TAG</link>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/$REPO/releases/tag/$TAG</sparkle:fullReleaseNotesLink>
      <description sparkle:descriptionFormat="plain-text"><![CDATA[$NOTES]]></description>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <enclosure url="https://github.com/$REPO/releases/download/$TAG/OpenMenuBar-$VERSION.zip" $SIGNATURE type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML
  xmllint --noout "$APPCAST"
fi
if has dmg; then
  step "DMG"
  STAGE="$WORK/dmg"
  mkdir -p "$STAGE"
  ditto "$APP" "$STAGE/OpenMenuBar.app"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "OpenMenuBar $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
  tmo codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
  if [[ $DRY -eq 0 ]]; then
    notarize "$DMG"
    xcrun stapler staple "$DMG"
    spctl -a -t open --context context:primary-signature -vv "$DMG"
  fi
  ASSETS+=("$DMG")
fi
for f in "${ASSETS[@]}"; do echo "$f  sha256 $(shasum -a 256 "$f" | awk '{print $1}')"; done

CASK="$WORK/openmenubar.rb"
if has brew; then
  SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
  sed -e "s/__VERSION__/$VERSION/" -e "s/__SHA256__/$SHA/" packaging/openmenubar.rb.template > "$CASK"
fi

if [[ $PUBLISH -eq 0 ]]; then
  step "Not publishing ($([[ $DRY -eq 1 ]] && echo dry run || echo local)). Files are in $WORK"
  echo "$NOTES"
  exit 0
fi

step "Tag and push $TAG"
git tag -a "$TAG" -m "OpenMenuBar $VERSION"
git_auth push origin "$TAG"

step "GitHub release"
gh release create "$TAG" "${ASSETS[@]}" --repo "$REPO" --title "OpenMenuBar $VERSION" --notes "$NOTES" --latest

# The appcast (Sparkle feed, SUFeedURL in App/Info.plist) lives in the tap next to the cask.
if has brew || has zip; then
  step "Homebrew cask and appcast"
  if [[ -n "${TAP_DIR:-}" ]]; then
    mkdir -p "$TAP_DIR/Casks"
    if has brew; then cp "$CASK" "$TAP_DIR/Casks/openmenubar.rb"; git -C "$TAP_DIR" add Casks/openmenubar.rb; fi
    cp "$APPCAST" "$TAP_DIR/openmenubar-appcast.xml"
    git -C "$TAP_DIR" add openmenubar-appcast.xml
    git -C "$TAP_DIR" commit -q -m "openmenubar $VERSION"
    git_auth -C "$TAP_DIR" push -q
    echo "Pushed to $TAP_DIR"
  else
    echo "TAP_DIR not set. Copy $APPCAST to the tap's root$(has brew && echo " and $CASK into its Casks/ folder")."
  fi
fi
