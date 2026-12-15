#!/usr/bin/env bash
# ==============================================================================
# patch_self.sh — Generic Drop-In Unified Patch Manager for Any Project
# ==============================================================================
# Description:
#   A standalone, zero-dependency (beyond Bash + GNU patch) interactive patch
#   applier designed for Termux/Android and Linux repositories. Drop this file
#   into the root directory of ANY project to safely stage, preview, validate,
#   and apply unified diff (`patch -p1`) files.
#
# How It Works:
#   1. Auto-detects the project root folder from its own physical location.
#   2. Looks for <patch_name> in the project root folder first; if not present,
#      checks the configured download/source folder (default:
#      /storage/emulated/0/Download) and moves it into the project folder.
#   3. Offers an immediate prompt to discard/trash the patch before inspecting.
#   4. Normalizes CRLF line endings, lists target files, and runs `patch --dry-run`.
#   5. Leaves the patch untouched in the project folder if you decline applying,
#      archives applied patches as `<name>.old` in `.trash/`, and quarantines
#      conflicting patches as `<name>.fail` in `.trash/`.
#   6. Validates all `.sh` files in the project with `bash -n` and automatically
#      moves `.orig` backup and related patch artifact files into `.trash/`.
#
# Usage:
#   bash ./patch_self.sh [options] [custom_patch_path]
#
# Options:
#   -s, --source-dir <dir>   Override download/inbox directory to pull patches from
#   -n, --name <filename>    Override default patch filename (default: update.patch)
#   -h, --help               Show this help message
#
# Environment Variables:
#   PATCH_SOURCE_DIR         Default inbox directory (default: /storage/emulated/0/Download)
#   PATCH_DEFAULT_NAME       Default patch filename (default: update.patch)
#   PATCH_BACKUP_SUFFIX      Backup file suffix (default: .orig)
# ==============================================================================

set -Eeuo pipefail

# Canonical loop to resolve symlinks or direct execution path cleanly
SOURCE="${BASH_SOURCE[0]}"
while [ -h "$SOURCE" ]; do
    DIR="$(cd -P "$(dirname "$SOURCE")" &>/dev/null && pwd)"
    SOURCE="$(readlink "$SOURCE")"
    [[ $SOURCE != /* ]] && SOURCE="$DIR/$SOURCE"
done
SCRIPT_DIR="$(cd -P "$(dirname "$SOURCE")" &>/dev/null && pwd)"
PROJECT_NAME="$(basename "$SCRIPT_DIR")"
TRASH_DIR="${SCRIPT_DIR}/.trash"

# Configurable Defaults (can be overridden via env vars or CLI flags)
PATCH_SOURCE_DIR="${PATCH_SOURCE_DIR:-/storage/emulated/0/Download}"
PATCH_DEFAULT_NAME="${PATCH_DEFAULT_NAME:-update.patch}"
BACKUP_SUFFIX="${PATCH_BACKUP_SUFFIX:-.orig}"
CUSTOM_PATCH_PATH=""

# ANSI Colors
C_RESET="\033[0m"
C_BOLD="\033[1m"
C_RED="\033[1;31m"
C_GREEN="\033[1;32m"
C_YELLOW="\033[1;33m"
C_BLUE="\033[1;34m"
C_CYAN="\033[1;36m"
C_DIM="\033[2m"

show_patch_help() {
    echo -e "${C_BOLD}Usage:${C_RESET} bash ./$(basename "${BASH_SOURCE[0]}") [options] [custom_patch_path]"
    echo ""
    echo -e "${C_BOLD}Options:${C_RESET}"
    echo -e "  ${C_CYAN}-s, --source-dir <dir>${C_RESET}   Inbox/Download directory to pull patches from (default: ${PATCH_SOURCE_DIR})"
    echo -e "  ${C_CYAN}-n, --name <filename>${C_RESET}    Patch filename to look for (default: ${PATCH_DEFAULT_NAME})"
    echo -e "  ${C_CYAN}-h, --help${C_RESET}               Show this help message"
    echo ""
    echo -e "${C_BOLD}Environment Overrides:${C_RESET}"
    echo -e "  PATCH_SOURCE_DIR, PATCH_DEFAULT_NAME, PATCH_BACKUP_SUFFIX"
}

while [[ "$#" -gt 0 ]]; do
    case "$1" in
        -s|--source-dir)
            if [[ -z "${2:-}" ]]; then echo "Error: --source-dir requires a directory path."; exit 1; fi
            PATCH_SOURCE_DIR="$2"; shift 2 ;;
        -n|--name)
            if [[ -z "${2:-}" ]]; then echo "Error: --name requires a filename."; exit 1; fi
            PATCH_DEFAULT_NAME="$2"; shift 2 ;;
        -h|--help)
            show_patch_help; exit 0 ;;
        -*)
            echo "Unknown option: $1"; show_patch_help; exit 1 ;;
        *)
            CUSTOM_PATCH_PATH="$1"; shift ;;
    esac
done

LOCAL_PATCH_FILE="${SCRIPT_DIR}/${PATCH_DEFAULT_NAME}"
INBOX_PATCH_FILE="${PATCH_SOURCE_DIR%/}/${PATCH_DEFAULT_NAME}"
ACTIVE_PATCH_FILE=""

print_header() {
    echo ""
    echo -e "${C_BLUE}==================================================${C_RESET}"
    echo -e "${C_BOLD}  ${PROJECT_NAME} — Generic Safe Patch Manager${C_RESET}"
    echo -e "${C_BLUE}==================================================${C_RESET}"
    echo -e "  Project Dir : ${C_CYAN}${SCRIPT_DIR}${C_RESET}"
    echo -e "  Inbox Dir   : ${C_CYAN}${PATCH_SOURCE_DIR}${C_RESET}"
    echo -e "${C_BLUE}--------------------------------------------------${C_RESET}"
    echo ""
}

move_to_trash() {
    local src_file="$1"
    local override_name="${2:-}"
    [ -e "$src_file" ] || return 0

    mkdir -p "$TRASH_DIR"
    local base_name
    base_name="${override_name:-$(basename "$src_file")}"
    local dest_file="${TRASH_DIR}/${base_name}"

    if [ -e "$dest_file" ]; then
        local stamp
        stamp="$(date +%Y%m%d_%H%M%S)"
        dest_file="${TRASH_DIR}/${base_name}.${stamp}"
    fi

    echo "trash: $(basename "$src_file")"
    mv -f "$src_file" "$dest_file"
}

cleanup_backup_files() {
    local artifacts=()
    mapfile -d '' artifacts < <(
        find "$SCRIPT_DIR" -maxdepth 2 \
            -path "$TRASH_DIR" -prune -o \
            -type f \( -name "*${BACKUP_SUFFIX}" -o -name "*.rej" -o -name "*.old" -o -name "*.fail" -o -name "*.trashed" \) \
            -print0
    )
    if [ "${#artifacts[@]}" -gt 0 ]; then
        echo ""
        echo -e "${C_CYAN}[Trash]${C_RESET} Moving ${#artifacts[@]} backup/patch artifact(s) to ${TRASH_DIR}..."
        for item in "${artifacts[@]}"; do
            move_to_trash "$item"
        done
    fi
}

syntax_check_scripts() {
    local sh_files=()
    mapfile -d '' sh_files < <(
        find "$SCRIPT_DIR" -maxdepth 2 \
            -path "$TRASH_DIR" -prune -o \
            -type f -name "*.sh" -print0
    )
    if [ "${#sh_files[@]}" -eq 0 ]; then
        return 0
    fi

    local failed=0
    echo ""
    echo -e "${C_BOLD}Running Bash syntax checks (bash -n)...${C_RESET}"
    for sh_file in "${sh_files[@]}"; do
        if ! bash -n "$sh_file"; then
            echo -e "  ${C_RED}[FAIL]${C_RESET} $(basename "$sh_file")"
            failed=1
        fi
    done

    if [ "$failed" -eq 0 ]; then
        echo -e "  ${C_GREEN}[OK]${C_RESET} All ${#sh_files[@]} shell script(s) passed syntax validation."
    else
        echo -e "  ${C_RED}[ERROR]${C_RESET} One or more scripts have syntax errors!"
        return 1
    fi
}

cd "$SCRIPT_DIR"
print_header

if ! command -v patch &> /dev/null; then
    echo -e "${C_RED}[Error]${C_RESET} GNU 'patch' is not installed. Run: ${C_BOLD}pkg install patch -y${C_RESET}"
    exit 1
fi

# Discover matching patches (exact name plus browser numbered duplicates like "update (1).patch")
collect_candidate_patches() {
    local base_stem="${PATCH_DEFAULT_NAME%.*}"
    local base_ext=""
    if [[ "$PATCH_DEFAULT_NAME" == *.* ]]; then
        base_ext=".${PATCH_DEFAULT_NAME##*.}"
    fi
    local glob_exact="${PATCH_DEFAULT_NAME}"
    local glob_numbered="${base_stem} (*)${base_ext}"

    local raw_hits=()
    mapfile -d '' raw_hits < <(
        find "$SCRIPT_DIR" -maxdepth 1 -type f \( -name "$glob_exact" -o -name "$glob_numbered" \) -print0 2>/dev/null
        if [[ -d "${PATCH_SOURCE_DIR%/}" ]]; then
            find "${PATCH_SOURCE_DIR%/}" -maxdepth 1 -type f \( -name "$glob_exact" -o -name "$glob_numbered" \) -print0 2>/dev/null
        fi
    )

    CANDIDATE_PATCHES=()
    if [[ "${#raw_hits[@]}" -gt 0 ]]; then
        mapfile -d '' CANDIDATE_PATCHES < <(
            for f in "${raw_hits[@]}"; do
                mtime=$(stat -c '%Y' "$f" 2>/dev/null || echo 0)
                printf '%015d\t%s\0' "$mtime" "$f"
            done | sort -z -k1,1n | cut -z -f2-
        )
    fi
}

stage_patch_file() {
    local chosen="$1"
    if [[ "$(dirname "$chosen")" == "$SCRIPT_DIR" ]]; then
        ACTIVE_PATCH_FILE="$chosen"
        echo -e "${C_CYAN}[Staged]${C_RESET} Using patch in project folder:"
        echo -e "         ${ACTIVE_PATCH_FILE}"
        echo ""
    else
        echo -e "${C_CYAN}[Import]${C_RESET} Moving patch from inbox into project folder..."
        mv -vf "$chosen" "$LOCAL_PATCH_FILE"
        ACTIVE_PATCH_FILE="$LOCAL_PATCH_FILE"
        echo ""
    fi
}

# Resolve patch location:
# 1. Explicit custom path argument
# 2. Auto-detect exact + browser-numbered duplicates ("update (1).patch") in project & inbox
if [[ -n "$CUSTOM_PATCH_PATH" ]]; then
    if [ ! -f "$CUSTOM_PATCH_PATH" ]; then
        echo -e "${C_YELLOW}[Notice]${C_RESET} Custom patch file not found at: ${CUSTOM_PATCH_PATH}"
        echo ""
        exit 0
    fi
    ACTIVE_PATCH_FILE="$CUSTOM_PATCH_PATH"
else
    CANDIDATE_PATCHES=()
    collect_candidate_patches

    if [[ "${#CANDIDATE_PATCHES[@]}" -eq 0 ]]; then
        echo -e "${C_YELLOW}[Notice]${C_RESET} No patch file found in project folder or inbox:"
        echo -e "         Project : ${LOCAL_PATCH_FILE}"
        echo -e "         Inbox   : ${INBOX_PATCH_FILE}"
        cleanup_backup_files
        echo ""
        exit 0
    elif [[ "${#CANDIDATE_PATCHES[@]}" -eq 1 ]]; then
        stage_patch_file "${CANDIDATE_PATCHES[0]}"
    else
        echo -e "${C_YELLOW}[Multiple Patches Detected]${C_RESET} Found ${#CANDIDATE_PATCHES[@]} matching patches (sorted oldest -> newest):"
        idx=1
        for p in "${CANDIDATE_PATCHES[@]}"; do
            p_size=$(wc -c < "$p" | tr -d '[:space:]')
            p_time=$(date -r "$p" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "unknown-time")
            loc_tag="inbox"
            [[ "$(dirname "$p")" == "$SCRIPT_DIR" ]] && loc_tag="project"
            echo -e "  ${C_CYAN}[${idx}]${C_RESET} $(basename "$p") (${loc_tag}, ${p_size} bytes, ${p_time})"
            idx=$((idx + 1))
        done
        echo ""
        echo -e "  ${C_BOLD}[o]${C_RESET} Apply the ${C_GREEN}oldest${C_RESET} patch only ($(basename "${CANDIDATE_PATCHES[0]}"))"
        echo -e "  ${C_BOLD}[d]${C_RESET} Move the ${C_YELLOW}oldest${C_RESET} patch to .trash ($(basename "${CANDIDATE_PATCHES[0]}"))"
        echo -e "  ${C_BOLD}[a]${C_RESET} Move ${C_RED}ALL${C_RESET} ${#CANDIDATE_PATCHES[@]} patches to .trash"
        echo -e "  ${C_BOLD}[q]${C_RESET} Quit without changes"
        echo ""
        read -n 1 -r -p "Choose action [o/d/a/q]: " multi_ans
        echo ""
        echo ""
        case "$multi_ans" in
            [oO])
                stage_patch_file "${CANDIDATE_PATCHES[0]}"
                ;;
            [dD])
                move_to_trash "${CANDIDATE_PATCHES[0]}" "$(basename "${CANDIDATE_PATCHES[0]}").trashed"
                echo -e "${C_YELLOW}[Trashed]${C_RESET} Moved oldest patch to ${TRASH_DIR}/"
                echo ""
                exit 0
                ;;
            [aA])
                for p in "${CANDIDATE_PATCHES[@]}"; do
                    move_to_trash "$p" "$(basename "$p").trashed"
                done
                echo -e "${C_YELLOW}[Trashed]${C_RESET} Moved all ${#CANDIDATE_PATCHES[@]} patches to ${TRASH_DIR}/"
                echo ""
                exit 0
                ;;
            *)
                echo -e "${C_YELLOW}[Aborted]${C_RESET} No changes made."
                echo ""
                exit 0
                ;;
        esac
    fi
fi

PATCH_SIZE=$(wc -c < "$ACTIVE_PATCH_FILE" | tr -d '[:space:]')
PATCH_LINES=$(wc -l < "$ACTIVE_PATCH_FILE" | tr -d '[:space:]')
echo -e "Active Patch : ${C_BOLD}${ACTIVE_PATCH_FILE}${C_RESET} (${PATCH_SIZE} bytes, ${PATCH_LINES} lines)"
echo ""

# Option at the very beginning to discard/trash the patch file immediately
read -t 3 -n 1 -r -p "Discard/trash this patch file right now before checking? (3s) [y/N]: " trash_now || true

if [[ "$trash_now" =~ ^[yY]$ ]]; then
    echo ""
    move_to_trash "$ACTIVE_PATCH_FILE" "$(basename "$ACTIVE_PATCH_FILE").trashed"
    echo -e "${C_YELLOW}[Discarded]${C_RESET} Patch moved to ${TRASH_DIR}/$(basename "$ACTIVE_PATCH_FILE").trashed"
    echo ""
    exit 0
fi

# Strip CRLF line endings automatically if present
if grep -q $'\r' "$ACTIVE_PATCH_FILE" 2>/dev/null; then
    echo ""
    echo -e "${C_YELLOW}[Notice]${C_RESET} Converting Windows CRLF line endings to Unix LF..."
    sed -i 's/\r$//' "$ACTIVE_PATCH_FILE"
fi

echo ""
echo -e "${C_BOLD}1. Previewing affected files:${C_RESET}"
grep -E '^(\+\+\+|---) ' "$ACTIVE_PATCH_FILE" | sed 's/^/   /' || true

echo ""
echo -e "${C_BOLD}2. Running dry-run verification...${C_RESET}"
echo -e "${C_DIM}--------------------------------------------------${C_RESET}"
if patch -p1 --dry-run < "$ACTIVE_PATCH_FILE"; then
    echo -e "${C_DIM}--------------------------------------------------${C_RESET}"
    echo -e "${C_GREEN}[SUCCESS]${C_RESET} Dry-run passed cleanly with zero conflicts."
    echo ""
    read -n 1 -r -p "Apply this patch now? [y/N]: " apply_ans
    echo ""
    if [[ "$apply_ans" =~ ^[yY]$ ]]; then
        if patch -p1 -b -z "$BACKUP_SUFFIX" < "$ACTIVE_PATCH_FILE"; then
            chmod +x "${SCRIPT_DIR}"/*.sh 2>/dev/null || true
            move_to_trash "$ACTIVE_PATCH_FILE" "$(basename "$ACTIVE_PATCH_FILE").old"
            syntax_check_scripts
            cleanup_backup_files
            echo ""
            echo -e "${C_GREEN}==================================================${C_RESET}"
            echo -e "${C_GREEN}  Patch applied successfully!${C_RESET}"
            echo -e "${C_GREEN}==================================================${C_RESET}"
            echo ""
        else
            echo -e "${C_RED}[ERROR]${C_RESET} Patch application failed mid-way! Moving backup/reject artifacts to ${TRASH_DIR}..."
            cleanup_backup_files
            exit 1
        fi
    else
        echo -e "${C_YELLOW}[Aborted]${C_RESET} Patch was NOT applied. Staged file kept at:"
        echo -e "          ${ACTIVE_PATCH_FILE}"
        echo ""
    fi
else
    echo -e "${C_DIM}--------------------------------------------------${C_RESET}"
    echo -e "${C_RED}[FAILED]${C_RESET} Dry-run detected conflicts or mismatched context!"
    echo ""
    move_to_trash "$ACTIVE_PATCH_FILE" "$(basename "$ACTIVE_PATCH_FILE").fail"
    cleanup_backup_files
    echo -e "${C_RED}Patch quarantined in:${C_RESET} ${TRASH_DIR}/$(basename "$ACTIVE_PATCH_FILE").fail"
    echo ""
    exit 1
fi
