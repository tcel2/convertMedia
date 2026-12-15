#!/data/data/com.termux/files/usr/bin/bash

echo "not tested"
exit

set -euo pipefail

BASE_DIR="/storage/emulated/0/DriveSyncFiles/bin"
INPUT_ARG="${1:-}"

if [[ -z "$INPUT_ARG" ]]; then
    echo "Usage: $(basename "$0") <path-to-patch-or-url> [project-name]"
    exit 1
fi

PATCH_FILE=""
TEMP_PATCH=""

cleanup() {
    if [[ -n "$TEMP_PATCH" && -f "$TEMP_PATCH" ]]; then
        rm -f "$TEMP_PATCH"
    fi
}
trap cleanup EXIT

if [[ "$INPUT_ARG" =~ ^https?:// ]]; then
    TEMP_PATCH="$(mktemp "${TMPDIR:-/tmp}/termux_patch.XXXXXX.patch")"
    echo "Downloading patch from URL..."
    curl -fsSL "$INPUT_ARG" -o "$TEMP_PATCH"
    PATCH_FILE="$TEMP_PATCH"
elif [[ -f "$INPUT_ARG" ]]; then
    PATCH_FILE="$(realpath "$INPUT_ARG")"
else
    echo "Error: File or URL not found: $INPUT_ARG"
    exit 1
fi

PROJECT_NAME="${2:-}"

# Auto-detect project from filenames inside the patch if not explicitly passed
if [[ -z "$PROJECT_NAME" ]]; then
    FIRST_TARGET=$(grep -E '^(\+\+\+|---) [ab]/' "$PATCH_FILE" | head -n 1 | sed -E 's#^(\+\+\+|---) [ab]/##')
    if [[ "$FIRST_TARGET" == *_* ]]; then
        CANDIDATE="${FIRST_TARGET%%_*}"
        if [[ -d "$BASE_DIR/$CANDIDATE" ]]; then
            PROJECT_NAME="$CANDIDATE"
        fi
    elif [[ "$FIRST_TARGET" == *.sh ]]; then
        CANDIDATE="${FIRST_TARGET%.sh}"
        if [[ -d "$BASE_DIR/$CANDIDATE" ]]; then
            PROJECT_NAME="$CANDIDATE"
        fi
    fi
fi

# Fallback interactive selection if project folder was not auto-detected
if [[ -z "$PROJECT_NAME" ]]; then
    echo "Available projects in $BASE_DIR:"
    mapfile -t PROJECTS < <(find "$BASE_DIR" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort)
    if [[ ${#PROJECTS[@]} -eq 0 ]]; then
        echo "Error: No project directories found in $BASE_DIR"
        exit 1
    fi
    select proj in "${PROJECTS[@]}"; do
        if [[ -n "$proj" ]]; then
            PROJECT_NAME="$proj"
            break
        fi
    done
fi

TARGET_DIR="$BASE_DIR/$PROJECT_NAME"
if [[ ! -d "$TARGET_DIR" ]]; then
    echo "Error: Target project directory does not exist: $TARGET_DIR"
    exit 1
fi

echo "Target project: $TARGET_DIR"
cd "$TARGET_DIR"

echo "Running dry-run..."
patch -p1 --dry-run < "$PATCH_FILE"

read -r -p "All ok, apply patch to $PROJECT_NAME? [y/N]: " ans
if [[ "$ans" =~ ^[yY]$ ]]; then
    patch -p1 -b < "$PATCH_FILE"
    echo "Patch applied successfully (backups saved with .orig)."
else
    echo "Aborted."
fi
