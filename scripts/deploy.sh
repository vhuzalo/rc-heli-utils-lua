#!/usr/bin/env bash
set -euo pipefail

dry_run=false
if [[ ${1:-} == "--dry-run" ]]; then
  dry_run=true
  shift
fi

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 [--dry-run] <mounted-sd-root>" >&2
  exit 2
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
source_root="$repo_root/sdcard"
target_root=$(cd -- "$1" 2>/dev/null && pwd) || {
  echo "Error: target does not exist: $1" >&2
  exit 2
}

case "$target_root" in
  /|"${HOME:-__no_home__}"|"$repo_root")
    echo "Error: refusing unsafe deployment target: $target_root" >&2
    exit 2
    ;;
esac

if [[ ! -d "$target_root/SCRIPTS" ]]; then
  echo "Error: $target_root does not look like an EdgeTX SD card (missing SCRIPTS)." >&2
  exit 2
fi

while IFS= read -r -d '' source_file; do
  relative=${source_file#"$source_root/"}
  case "$relative" in
    */profiles.dat|*/presets.dat) continue ;;
  esac
  target_file="$target_root/$relative"
  if $dry_run; then
    echo "Would copy: $relative"
  else
    mkdir -p -- "$(dirname -- "$target_file")"
    cp -- "$source_file" "$target_file"
    echo "Copied: $relative"
  fi
done < <(find "$source_root" -type f -print0 | sort -z)

if $dry_run; then
  echo "Dry run complete; no files were changed."
else
  echo "Deployment complete: $target_root"
fi
