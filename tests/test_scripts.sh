#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
temp_root=$(mktemp -d)
trap 'rm -rf -- "$temp_root"' EXIT

mkdir -p "$temp_root/card/SCRIPTS/RCHELI"
printf 'profile-data\n' > "$temp_root/card/SCRIPTS/RCHELI/profiles.dat"
printf 'preset-data\n' > "$temp_root/card/SCRIPTS/RCHELI/presets.dat"

EDGETX_MOUNT_ROOTS="$temp_root/card" "$repo_root/scripts/deploy.sh" --dry-run >/dev/null
[[ ! -e "$temp_root/card/SCRIPTS/TOOLS/RCHELI.lua" ]]

"$repo_root/scripts/deploy.sh" --dry-run "$temp_root/card" >/dev/null
[[ ! -e "$temp_root/card/SCRIPTS/TOOLS/RCHELI.lua" ]]

EDGETX_MOUNT_ROOTS="$temp_root/card" "$repo_root/scripts/deploy.sh" >/dev/null
[[ -f "$temp_root/card/SCRIPTS/TOOLS/RCHELI.lua" ]]
[[ $(<"$temp_root/card/SCRIPTS/RCHELI/profiles.dat") == "profile-data" ]]
[[ $(<"$temp_root/card/SCRIPTS/RCHELI/presets.dat") == "preset-data" ]]

if "$repo_root/scripts/deploy.sh" / >/dev/null 2>&1; then
  echo "deploy accepted unsafe root target" >&2
  exit 1
fi

mkdir -p "$temp_root/other-card/SCRIPTS"
if EDGETX_MOUNT_ROOTS="$temp_root/card:$temp_root/other-card" "$repo_root/scripts/deploy.sh" --dry-run >/dev/null 2>&1; then
  echo "deploy accepted ambiguous automatic detection" >&2
  exit 1
fi

mkdir -p "$temp_root/no-card"
if EDGETX_MOUNT_ROOTS="$temp_root/no-card" "$repo_root/scripts/deploy.sh" --dry-run >/dev/null 2>&1; then
  echo "deploy accepted automatic detection without an EdgeTX card" >&2
  exit 1
fi

version=$(tr -d '[:space:]' < "$repo_root/sdcard/SCRIPTS/RCHELI/VERSION")
tag="v$version"
"$repo_root/scripts/package.sh" "$tag" "$temp_root/dist" >/dev/null
archive="$temp_root/dist/rc-heli-utils-edgetx-$tag.zip"
[[ -f "$archive" && -f "$archive.sha256" ]]
unzip -Z1 "$archive" | grep -qx 'SCRIPTS/TOOLS/RCHELI.lua'
if unzip -Z1 "$archive" | grep -Eq '(profiles|presets)\.dat$'; then
  echo "package contains mutable user data" >&2
  exit 1
fi

echo "Deployment and packaging tests passed"
