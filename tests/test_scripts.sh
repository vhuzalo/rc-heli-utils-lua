#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
temp_root=$(mktemp -d)
trap 'rm -rf -- "$temp_root"' EXIT

mkdir -p "$temp_root/card/SCRIPTS/RCHELI"
printf 'profile-data\n' > "$temp_root/card/SCRIPTS/RCHELI/profiles.dat"
printf 'preset-data\n' > "$temp_root/card/SCRIPTS/RCHELI/presets.dat"

"$repo_root/scripts/deploy.sh" --dry-run "$temp_root/card" >/dev/null
[[ ! -e "$temp_root/card/SCRIPTS/TOOLS/RCHELI.lua" ]]

"$repo_root/scripts/deploy.sh" "$temp_root/card" >/dev/null
[[ -f "$temp_root/card/SCRIPTS/TOOLS/RCHELI.lua" ]]
[[ $(<"$temp_root/card/SCRIPTS/RCHELI/profiles.dat") == "profile-data" ]]
[[ $(<"$temp_root/card/SCRIPTS/RCHELI/presets.dat") == "preset-data" ]]

if "$repo_root/scripts/deploy.sh" / >/dev/null 2>&1; then
  echo "deploy accepted unsafe root target" >&2
  exit 1
fi

"$repo_root/scripts/package.sh" v0.1.0 "$temp_root/dist" >/dev/null
archive="$temp_root/dist/rc-heli-utils-edgetx-v0.1.0.zip"
[[ -f "$archive" && -f "$archive.sha256" ]]
unzip -Z1 "$archive" | grep -qx 'SCRIPTS/TOOLS/RCHELI.lua'
if unzip -Z1 "$archive" | grep -Eq '(profiles|presets)\.dat$'; then
  echo "package contains mutable user data" >&2
  exit 1
fi

echo "Deployment and packaging tests passed"
