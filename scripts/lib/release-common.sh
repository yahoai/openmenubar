#!/bin/bash
# Shared helpers for scripts/release-sdk.sh and scripts/release-app.sh. Source it, don't run it.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REPO="${REPO:-yahoai/openmenubar}"

step() { echo; echo "==> $*"; }
die()  { echo "error: $*" >&2; exit 1; }
warn() { echo "warning: $*" >&2; }

# git over HTTPS with the gh login, without touching global git config
git_auth() { git -c credential.helper= -c 'credential.helper=!gh auth git-credential' "$@"; }

check_semver() { # <version>
  [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version must be X.Y.Z, got '$1'"
}

# Release from a pushed main with no existing tag, with no uncommitted changes in <paths>
# (everything when no paths are given). In dry-run, problems are warnings.
check_git() { # <tag> <dry-run 0|1> [paths...]
  local tag="$1" dry="$2" report=die
  shift 2
  [[ "$dry" -eq 1 ]] && report=warn
  [[ "$(git -C "$ROOT" branch --show-current)" == "main" ]] || $report "not on main"
  [[ -z "$(git -C "$ROOT" status --porcelain -- "$@")" ]] || $report "uncommitted changes in ${*:-the working tree}"
  git_auth -C "$ROOT" fetch -q origin main --tags || $report "could not fetch origin"
  [[ "$(git -C "$ROOT" rev-parse HEAD)" == "$(git -C "$ROOT" rev-parse origin/main 2>/dev/null)" ]] \
    || $report "HEAD is not origin/main (push or pull first)"
  if git -C "$ROOT" rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    die "tag $tag already exists"
  fi
}

# Prints the notes of "### <version>" under "## <section>" in CHANGELOG.md. Empty if missing.
changelog_notes() { # <section: SDK|App> <version>
  python3 -I - "$ROOT/CHANGELOG.md" "$1" "$2" <<'PY'
import sys
path, section, version = sys.argv[1:4]
out, in_section, in_version = [], False, False
for line in open(path, encoding="utf-8"):
    if line.startswith("## "):
        in_section = line[3:].strip() == section
        in_version = False
        continue
    if in_section and line.startswith("### "):
        in_version = line[4:].split()[0] == version if line[4:].split() else False
        continue
    if in_version:
        out.append(line)
print("".join(out).strip())
PY
}
