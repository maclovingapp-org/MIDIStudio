#!/bin/zsh
# Version management for MIDI Studio. The single source of truth is Config/Version.xcconfig.
#
#   scripts/version.sh show                     Print "1.0.2 (3)"
#   scripts/version.sh next [patch|minor|major] Print the next release version without changing anything
#   scripts/version.sh bump [patch|minor|major] Set the next release version AND increment the build number (once per release)
#   scripts/version.sh dev-build-number         Print a collision-safe, monotonically increasing build number for
#                                               CI/development builds without editing any file: "<release build>.<commit count>"
#
# Release builds use the integer build number in Version.xcconfig. Development builds append the git commit
# count ("3.412"). macOS compares CFBundleVersion component-wise, so 3 < 3.412 < 4 and numbers never go backwards.
set -euo pipefail
ROOT=${0:A:h:h}
FILE="$ROOT/Config/Version.xcconfig"

current_version() { sed -n 's/^MARKETING_VERSION = //p' "$FILE"; }
current_build() { sed -n 's/^CURRENT_PROJECT_VERSION = //p' "$FILE"; }

next_version() {
  local kind=${1:-patch} version=$(current_version)
  local major=${version%%.*} rest=${version#*.}
  local minor=${rest%%.*} patch=${rest#*.}
  case $kind in
    patch) patch=$((patch + 1)) ;;
    minor) minor=$((minor + 1)); patch=0 ;;
    major) major=$((major + 1)); minor=0; patch=0 ;;
    *) echo "Unknown release type: $kind (use patch, minor or major)" >&2; exit 2 ;;
  esac
  echo "$major.$minor.$patch"
}

validate() {
  [[ $(current_version) =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { echo "Invalid MARKETING_VERSION in $FILE" >&2; exit 1; }
  [[ $(current_build) =~ '^[0-9]+$' ]] || { echo "Invalid CURRENT_PROJECT_VERSION in $FILE" >&2; exit 1; }
}

validate
case ${1:-show} in
  show) echo "$(current_version) ($(current_build))" ;;
  next) next_version ${2:-patch} ;;
  bump)
    new_version=$(next_version ${2:-patch})
    new_build=$(( $(current_build) + 1 ))
    cat > "$FILE" <<CONF
// Managed by scripts/version.sh — do not edit by hand.
MARKETING_VERSION = $new_version
CURRENT_PROJECT_VERSION = $new_build
CONF
    echo "$new_version ($new_build)"
    ;;
  set)
    # Explicitly choose a version (e.g. the first release keeps 1.0.0). Build number still increments.
    [[ ${2:-} =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { echo "usage: version.sh set X.Y.Z" >&2; exit 2; }
    new_build=$(( $(current_build) + 1 ))
    printf '// Managed by scripts/version.sh — do not edit by hand.\nMARKETING_VERSION = %s\nCURRENT_PROJECT_VERSION = %s\n' "$2" "$new_build" > "$FILE"
    echo "$2 ($new_build)"
    ;;
  dev-build-number)
    count=$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null || echo 0)
    echo "$(current_build).$count"
    ;;
  *) sed -n '2,13p' "$0"; exit 2 ;;
esac
