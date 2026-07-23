#!/usr/bin/env bash
set -euo pipefail

dry_run=false
target_argument=""

usage() {
  cat >&2 <<EOF
Usage: $0 [--dry-run] [mounted-sd-root]

When mounted-sd-root is omitted, the script searches common Linux and macOS
mount locations for an EdgeTX SD card containing a SCRIPTS directory.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) dry_run=true ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "Error: unknown option: $1" >&2; usage; exit 2 ;;
    *)
      if [[ -n "$target_argument" ]]; then
        echo "Error: only one mounted SD-card root may be specified." >&2
        usage
        exit 2
      fi
      target_argument=$1
      ;;
  esac
  shift
done

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd -- "$script_dir/.." && pwd)
source_root="$repo_root/sdcard"

detect_target() {
  local search_roots=()
  local candidates=()
  local configured_roots=()
  local search_root scripts_dir candidate existing duplicate

  if [[ -n ${EDGETX_MOUNT_ROOTS:-} ]]; then
    IFS=: read -r -a configured_roots <<< "$EDGETX_MOUNT_ROOTS"
    search_roots=("${configured_roots[@]}")
  else
    search_roots=(/Volumes /media /run/media /mnt)
  fi

  for search_root in "${search_roots[@]}"; do
    [[ -d "$search_root" ]] || continue
    if [[ -d "$search_root/SCRIPTS" ]]; then
      candidate=$(cd -- "$search_root" 2>/dev/null && pwd) || continue
      candidates+=("$candidate")
    fi
    while IFS= read -r -d '' scripts_dir; do
      candidate=$(cd -- "$(dirname -- "$scripts_dir")" 2>/dev/null && pwd) || continue
      duplicate=false
      for existing in "${candidates[@]}"; do
        if [[ "$existing" == "$candidate" ]]; then duplicate=true; break; fi
      done
      $duplicate || candidates+=("$candidate")
    done < <(find "$search_root" -mindepth 2 -maxdepth 3 -type d -name SCRIPTS -print0 2>/dev/null)
  done

  if [[ ${#candidates[@]} -eq 0 ]]; then
    echo "Error: no mounted EdgeTX SD card was found." >&2
    echo "Connect the radio in USB storage mode or pass the mount path explicitly." >&2
    return 2
  fi
  if [[ ${#candidates[@]} -gt 1 ]]; then
    echo "Error: multiple EdgeTX SD-card candidates were found:" >&2
    for candidate in "${candidates[@]}"; do echo "  $candidate" >&2; done
    echo "Pass the intended mount path explicitly." >&2
    return 2
  fi
  printf '%s\n' "${candidates[0]}"
}

if [[ -n "$target_argument" ]]; then
  target_root=$(cd -- "$target_argument" 2>/dev/null && pwd) || {
    echo "Error: target does not exist: $target_argument" >&2
    exit 2
  }
else
  target_root=$(detect_target) || exit $?
  echo "Detected EdgeTX SD card: $target_root"
fi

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
