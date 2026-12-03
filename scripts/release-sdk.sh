#!/bin/bash
# Release OpenMenuBarKit (Swift SDK): checks -> build and lint -> tag X.Y.Z -> GitHub Release.
# SwiftPM reads plain X.Y.Z tags, so apps can depend on: from: "X.Y.Z". See RELEASING.md.
#
# Usage: scripts/release-sdk.sh <version> [--dry-run]
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/release-common.sh"
cd "$ROOT"

VERSION=""; DRY=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY=1; shift ;;
    -h|--help) sed -n '2,6p' "${BASH_SOURCE[0]}"; exit 0 ;;
    -*)        die "unknown option: $1" ;;
    *)         [[ -z "$VERSION" ]] || die "unexpected argument: $1"; VERSION="$1"; shift ;;
  esac
done
check_semver "$VERSION"
TAG="$VERSION"

step "Preflight (tag $TAG)"
# Only the package matters for an SDK release; app work in progress may stay uncommitted.
check_git "$TAG" "$DRY" Package.swift Sources CHANGELOG.md
grep -q "static let current = \"$VERSION\"" Sources/OpenMenuBarKit/OpenMenuBarKitVersion.swift \
  || die "OpenMenuBarKitVersion.current is not \"$VERSION\""
NOTES="$(changelog_notes SDK "$VERSION")"
[[ -n "$NOTES" ]] || die "CHANGELOG.md has no '### $VERSION' notes under '## SDK'"
grep -q '^Needs: ' <<<"$NOTES" || die "'### $VERSION' notes need a 'Needs:' line (see RELEASING.md, SDK release notes)"
grep -q '^#### Upgrading' <<<"$NOTES" || die "'### $VERSION' notes need a '#### Upgrading' section (see RELEASING.md, SDK release notes)"

step "Build and lint"
swift build -c release
swiftlint lint --quiet --strict Sources

if [[ $DRY -eq 1 ]]; then
  step "Dry run: would tag $TAG, push it, and create a GitHub release with these notes"
  echo "$NOTES"
  exit 0
fi

step "Tag and push $TAG"
git tag -a "$TAG" -m "OpenMenuBarKit $VERSION"
git_auth push origin "$TAG"

step "GitHub release"
gh release create "$TAG" --repo "$REPO" --title "OpenMenuBarKit $VERSION" --notes "$NOTES" --latest=false

echo
echo "Done. Apps can use: .package(url: \"https://github.com/$REPO\", from: \"$VERSION\")"
