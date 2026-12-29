#!/data/data/com.termux/files/usr/bin/bash

set -Eeuo pipefail

strExec="$1"; shift
strProj="$1"; shift

: "${strProjectsPathBin:="/storage/emulated/0/DriveSyncFiles/bin"}"
target_script="${strProjectsPathBin}/${strProj}/${strExec}"

if [[ ! -f "$target_script" ]]; then
    echo "Error: Target script not found: $target_script" >&2
    exit 1
fi

exec bash "$target_script" "$@"
