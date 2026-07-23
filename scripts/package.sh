#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "Usage: $0 <vX.Y.Z> [output-directory]" >&2
  exit 2
fi

tag=$1
output_dir=${2:-dist}
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
version=$(tr -d '[:space:]' < "$repo_root/sdcard/SCRIPTS/RCHELI/VERSION")

if [[ "$tag" != "v$version" ]]; then
  echo "Error: tag $tag does not match VERSION $version" >&2
  exit 2
fi

mkdir -p -- "$output_dir"
output_dir=$(cd -- "$output_dir" && pwd)
archive="$output_dir/rc-heli-utils-edgetx-$tag.zip"
checksum="$archive.sha256"
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT

cp -R -- "$repo_root/sdcard/SCRIPTS" "$stage/SCRIPTS"
find "$stage" -type f \( -name 'profiles.dat' -o -name 'presets.dat' -o -name '.gitkeep' \) -delete

(
  cd -- "$stage"
  find SCRIPTS -type f -print | LC_ALL=C sort | zip -X -q "$archive" -@
)

if command -v sha256sum >/dev/null 2>&1; then
  (cd -- "$output_dir" && sha256sum "$(basename -- "$archive")" > "$(basename -- "$checksum")")
else
  (cd -- "$output_dir" && shasum -a 256 "$(basename -- "$archive")" > "$(basename -- "$checksum")")
fi

echo "$archive"
echo "$checksum"
