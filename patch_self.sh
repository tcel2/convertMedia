#!/usr/bin/env bash

set -Eeuo pipefail

# Canonical loop to resolve symlinks or direct execution path cleanly
SOURCE="${BASH_SOURCE[0]}"
while [ -h "$SOURCE" ]; do
    DIR="$(cd -P "$(dirname "$SOURCE")" &>/dev/null && pwd)"
    SOURCE="$(readlink "$SOURCE")"
    [[ $SOURCE != /* ]] && SOURCE="$DIR/$SOURCE"
done
SCRIPT_DIR="$(cd -P "$(dirname "$SOURCE")" &>/dev/null && pwd)"

PATCH_FILE="${1:-/storage/emulated/0/Download/update.patch}"
BACKUP_SUFFIX=".orig"

# ANSI Colors
C_RESET="\033[0m"
C_BOLD="\033[1m"
C_RED="\033[1;31m"
C_GREEN="\033[1;32m"
C_YELLOW="\033[1;33m"
C_BLUE="\033[1;34m"
C_CYAN="\033[1;36m"
C_DIM="\033[2m"

print_header() {
    echo ""
    echo -e "${C_BLUE}==================================================${C_RESET}"
    echo -e "${C_BOLD}  convertMedia — Safe Patch Manager${C_RESET}"
    echo -e "${C_BLUE}==================================================${C_RESET}"
    echo -e "  Target Repo : ${C_CYAN}${SCRIPT_DIR}${C_RESET}"
    echo -e "  Patch File  : ${C_CYAN}${PATCH_FILE}${C_RESET}"
    echo -e "${C_BLUE}--------------------------------------------------${C_RESET}"
    echo ""
}

cleanup_backup_files() {
    local backups=()
    mapfile -d '' backups < <(find "$SCRIPT_DIR" -maxdepth 2 -type f -name "*${BACKUP_SUFFIX}" -print0)
    if [ "${#backups[@]}" -gt 0 ]; then
        echo ""
        read -r -p "Clean up ${#backups[@]} backup (*${BACKUP_SUFFIX}) file(s)? [y/N]: " clean_ans
        if [[ "$clean_ans" =~ ^[yY]$ ]]; then
            for b in "${backups[@]}"; do
                rm -vf "$b"
            done
        else
            echo -e "${C_DIM}Keeping backup files in place.${C_RESET}"
        fi
    fi
}

syntax_check_scripts() {
    local failed=0
    echo ""
    echo -e "${C_BOLD}Running Bash syntax checks (bash -n)...${C_RESET}"
    while IFS= read -r -d '' sh_file; do
        if ! bash -n "$sh_file"; then
            echo -e "  ${C_RED}[FAIL]${C_RESET} $(basename "$sh_file")"
            failed=1
        fi
    done < <(find "$SCRIPT_DIR" -maxdepth 2 -type f -name "*.sh" -print0)

    if [ "$failed" -eq 0 ]; then
        echo -e "  ${C_GREEN}[OK]${C_RESET} All shell scripts passed syntax validation."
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

if [ ! -f "$PATCH_FILE" ]; then
    echo -e "${C_YELLOW}[Notice]${C_RESET} No patch file found at:"
    echo -e "         ${PATCH_FILE}"
    echo ""
    exit 0
fi

PATCH_SIZE=$(wc -c < "$PATCH_FILE" | tr -d '[:space:]')
PATCH_LINES=$(wc -l < "$PATCH_FILE" | tr -d '[:space:]')
echo -e "Found patch: ${C_BOLD}${PATCH_SIZE} bytes${C_RESET} (${PATCH_LINES} lines)"
echo ""

# Option at the very beginning to discard/trash the patch file immediately
read -r -p "Discard/trash this patch file right now before checking? [y/N]: " trash_now
if [[ "$trash_now" =~ ^[yY]$ ]]; then
    echo ""
    mv -vf "$PATCH_FILE" "${PATCH_FILE}.trashed"
    echo -e "${C_YELLOW}[Discarded]${C_RESET} Patch moved to ${PATCH_FILE}.trashed"
    echo ""
    exit 0
fi

# Strip CRLF line endings automatically if present
if grep -q $'\r' "$PATCH_FILE" 2>/dev/null; then
    echo ""
    echo -e "${C_YELLOW}[Notice]${C_RESET} Converting Windows CRLF line endings to Unix LF..."
    sed -i 's/\r$//' "$PATCH_FILE"
fi

echo ""
echo -e "${C_BOLD}1. Previewing affected files:${C_RESET}"
grep -E '^(\+\+\+|---) ' "$PATCH_FILE" | sed 's/^/   /' || true

echo ""
echo -e "${C_BOLD}2. Running dry-run verification...${C_RESET}"
echo -e "${C_DIM}--------------------------------------------------${C_RESET}"
if patch -p1 --dry-run < "$PATCH_FILE"; then
    echo -e "${C_DIM}--------------------------------------------------${C_RESET}"
    echo -e "${C_GREEN}[SUCCESS]${C_RESET} Dry-run passed cleanly with zero conflicts."
    echo ""
    read -r -p "Apply this patch now? [y/N]: " apply_ans
    echo ""
    if [[ "$apply_ans" =~ ^[yY]$ ]]; then
        if patch -p1 -b -z "$BACKUP_SUFFIX" < "$PATCH_FILE"; then
            chmod +x "${SCRIPT_DIR}"/*.sh 2>/dev/null || true
            mv -vf "$PATCH_FILE" "${PATCH_FILE}.old"
            syntax_check_scripts
            cleanup_backup_files
            echo ""
            echo -e "${C_GREEN}==================================================${C_RESET}"
            echo -e "${C_GREEN}  Patch applied successfully!${C_RESET}"
            echo -e "${C_GREEN}==================================================${C_RESET}"
            echo ""
        else
            echo -e "${C_RED}[ERROR]${C_RESET} Patch application failed mid-way! Check *${BACKUP_SUFFIX} files."
            exit 1
        fi
    else
        echo -e "${C_YELLOW}[Aborted]${C_RESET} Patch was NOT applied. File kept at:"
        echo -e "          ${PATCH_FILE}"
        echo ""
    fi
else
    echo -e "${C_DIM}--------------------------------------------------${C_RESET}"
    echo -e "${C_RED}[FAILED]${C_RESET} Dry-run detected conflicts or mismatched context!"
    echo ""
    mv -vf "$PATCH_FILE" "${PATCH_FILE}.fail"
    echo -e "${C_RED}Patch quarantined as:${C_RESET} ${PATCH_FILE}.fail"
    echo ""
    exit 1
fi
