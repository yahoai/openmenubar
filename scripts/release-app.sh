#!/bin/bash
# Release the OpenMenuBar app: archive -> Developer ID sign -> notarize -> staple -> zip
# -> tag app-X.Y.Z -> GitHub Release -> Homebrew cask. See RELEASING.md.
#
# Usage: scripts/release-app.sh <version> [--dry-run]
#   --dry-run  builds and signs, then stops before notarizing, tagging and publishing.
#
# Signing and notary settings come from the environment or scripts/release.local.env (not in git):
#   SIGN_IDENTITY   SHA-1 of the "Developer ID Application" identity
#   NOTARY_KEY      path to the App Store Connect API key (.p8)
#   NOTARY_KEY_ID, NOTARY_ISSUER
#   TAP_DIR         optional local clone of the Homebrew tap; the cask is written and pushed there
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/release-common.sh"
cd "$ROOT"
[[ -f scripts/release.local.env ]] && source scripts/release.local.env

KEYCHAIN_TIMEOUT="${KEYCHAIN_TIMEOUT:-120}"
tmo() { perl -e 'alarm shift; exec @ARGV' "$KEYCHAIN_TIMEOUT" "$@"; }

VERSION=""; DRY=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY=1; shift ;;
    -h|--help) sed -n '2,13p' "${BASH_SOURCE[0]}"; exit 0 ;;
    -*)        die "unknown option: $1" ;;
    *)         [[ -z "$VERSION" ]] || die "unexpected argument: $1"; VERSION="$1"; shift ;;
  esac
done
check_semver "$VERSION"
TAG="app-$VERSION"
WORK="$ROOT/build/release-app"
APP="$WORK/OpenMenuBar.xcarchive/Products/Applications/OpenMenuBar.app"
ZIP="$WORK/OpenMenuBar-$VERSION.zip"

step "Preflight (tag $TAG)"
check_git "$TAG" "$DRY"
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
tmo codesign --force --timestamp --options runtime --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

if [[ $DRY -eq 1 ]]; then
  step "Dry run: would notarize, staple, zip, tag $TAG, publish the release and update the cask"
  echo "$NOTES"
  exit 0
fi

step "Notarize and staple"
ditto -c -k --keepParent "$APP" "$WORK/notarize.zip"
xcrun notarytool submit "$WORK/notarize.zip" --wait \
  --key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER"
xcrun stapler staple "$APP"
spctl -a -vv "$APP"

step "Zip"
ditto -c -k --keepParent "$APP" "$ZIP"
SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
echo "$ZIP  sha256 $SHA"

step "Tag and push $TAG"
git tag -a "$TAG" -m "OpenMenuBar $VERSION"
git_auth push origin "$TAG"

step "GitHub release"
gh release create "$TAG" "$ZIP" --repo "$REPO" --title "OpenMenuBar $VERSION" --notes "$NOTES" --latest

step "Homebrew cask"
CASK="$WORK/openmenubar.rb"
sed -e "s/__VERSION__/$VERSION/" -e "s/__SHA256__/$SHA/" packaging/openmenubar.rb.template > "$CASK"
if [[ -n "${TAP_DIR:-}" ]]; then
  mkdir -p "$TAP_DIR/Casks"
  cp "$CASK" "$TAP_DIR/Casks/openmenubar.rb"
  git -C "$TAP_DIR" add Casks/openmenubar.rb
  git -C "$TAP_DIR" commit -q -m "openmenubar $VERSION"
  git_auth -C "$TAP_DIR" push -q
  echo "Cask pushed to $TAP_DIR"
else
  echo "TAP_DIR not set. Copy $CASK into the tap's Casks/ folder."
fi
