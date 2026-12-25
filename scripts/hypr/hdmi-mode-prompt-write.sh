#!/usr/bin/env bash
set -euo pipefail

out_file="${1:-}"
mode="${2:-}"

case "$mode" in
  etendu|interne-seul|externe-seul) ;;
  *)
    exit 1
    ;;
esac

[[ -n "$out_file" ]] || exit 1
printf '%s\n' "$mode" > "$out_file"
