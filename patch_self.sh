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
#   3. If no patch is found, checks `tmp_generateUpdatePatch.py` (or lets you
#      paste Python patch-generator code), lists guessed file write targets,
#      prompts if writes differ from `update.patch` / `/tmp/patch_self.sh`, and
#      runs it to generate `update.patch`.
#   4. Offers an immediate prompt to discard/trash the patch before inspecting.
#   5. Normalizes CRLF line endings, lists target files, and runs `patch --dry-run`.
#   6. Leaves the patch untouched in the project folder if you decline applying,
#      archives applied patches as `<name>.old` in `.trash/`, and quarantines
#      conflicting patches as `<name>.fail` in `.trash/`.
#   7. Validates all `.sh` files in the project with `bash -n` and automatically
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
GENERATOR_PY_FILE="${SCRIPT_DIR}/tmp_generateUpdatePatch.py"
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

validate_and_run_generator_py() {
    local py_file="$1"
    local expected_patch="$2"

    if ! command -v python3 &> /dev/null; then
        echo -e "${C_RED}[Error]${C_RESET} 'python3' is not installed. Run: ${C_BOLD}pkg install python -y${C_RESET}"
        return 1
    fi

    local resolved_tmp_dir=""
    if [[ ! -d "/tmp" || ! -w "/tmp" ]]; then
        for cand_tmp in "${PREFIX:-}/tmp" "/data/data/com.termux/files/usr/tmp" "${TMPDIR:-}"; do
            if [[ -n "$cand_tmp" && -d "$cand_tmp" && -w "$cand_tmp" ]]; then
                resolved_tmp_dir="${cand_tmp%/}"
                break
            fi
        done
        if [[ -n "$resolved_tmp_dir" ]]; then
            local rewrite_rc=0
            python3 - "$py_file" "$resolved_tmp_dir" <<'PYEOF' || rewrite_rc=$?
import re
import sys

py_path, target_tmp = sys.argv[1], sys.argv[2]
with open(py_path, "r", encoding="utf-8", errors="replace") as f:
    src = f.read()

updated = src.replace("/tmp/", target_tmp + "/")
updated = re.sub(r'(["\'])/tmp\1', lambda m: f"{m.group(1)}{target_tmp}{m.group(1)}", updated)

if updated != src:
    with open(py_path, "w", encoding="utf-8") as f:
        f.write(updated)
    sys.exit(10)
sys.exit(0)
PYEOF
            if [[ "$rewrite_rc" -eq 10 ]]; then
                echo -e "${C_YELLOW}[Termux]${C_RESET} /tmp is read-only; rewrote /tmp references in $(basename "$py_file") to ${resolved_tmp_dir}."
            fi
        fi
    fi

    echo -e "${C_CYAN}[Inspect]${C_RESET} Validating Python syntax and guessing file write targets..."
    local inspect_out=""
    local inspect_rc=0
    inspect_out=$(python3 - "$py_file" "$expected_patch" "$resolved_tmp_dir" <<'PYEOF'
import ast
import os
import sys

py_path = sys.argv[1]
expected_patch = sys.argv[2]
resolved_tmp_dir = sys.argv[3]

with open(py_path, "r", encoding="utf-8", errors="replace") as f:
    src = f.read()

if not src.strip():
    print("ERR:File is empty.")
    sys.exit(2)

try:
    tree = ast.parse(src, filename=py_path)
except SyntaxError as e:
    print(f"ERR:Python syntax error on line {e.lineno}: {e.msg}")
    sys.exit(2)

if not tree.body:
    print("ERR:No executable Python statements found.")
    sys.exit(2)

hint_types = (
    ast.Import, ast.ImportFrom, ast.Call, ast.Assign,
    ast.AnnAssign, ast.With, ast.FunctionDef
)
if not any(isinstance(node, hint_types) for node in ast.walk(tree)):
    print("ERR:Content does not look like executable Python code.")
    sys.exit(2)

str_vars = {}
for node in ast.walk(tree):
    if isinstance(node, ast.Assign) and isinstance(node.value, ast.Constant) and isinstance(node.value.value, str):
        for t in node.targets:
            if isinstance(t, ast.Name):
                str_vars[t.id] = node.value.value

def resolve_str(node):
    if isinstance(node, ast.Constant) and isinstance(node.value, str):
        return node.value
    if isinstance(node, ast.Name) and node.id in str_vars:
        return str_vars[node.id]
    if isinstance(node, ast.JoinedStr):
        parts = []
        for v in node.values:
            if isinstance(v, ast.Constant) and isinstance(v.value, str):
                parts.append(v.value)
            elif isinstance(v, ast.FormattedValue):
                s = resolve_str(v.value)
                parts.append(s if s is not None else "<expr>")
        return "".join(parts)
    if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute):
        if node.func.attr == "join" and node.args:
            items = [resolve_str(a) or "<expr>" for a in node.args]
            return "/".join(items)
    return None

def is_write_mode(mode_str):
    return any(ch in mode_str for ch in ("w", "a", "x", "+"))

guessed_writes = []
has_unresolved_write = False

def add_target(val):
    if val not in guessed_writes:
        guessed_writes.append(val)

for node in ast.walk(tree):
    if not isinstance(node, ast.Call):
        continue
    func = node.func
    if isinstance(func, ast.Name) and func.id == "open":
        mode_val = "r"
        if len(node.args) >= 2:
            m = resolve_str(node.args[1])
            mode_val = m if m is not None else "<dynamic>"
        for kw in node.keywords:
            if kw.arg == "mode":
                m = resolve_str(kw.value)
                mode_val = m if m is not None else "<dynamic>"
        if mode_val == "<dynamic>" or is_write_mode(mode_val):
            target = resolve_str(node.args[0]) if node.args else None
            if target:
                add_target(target)
            else:
                has_unresolved_write = True
                add_target("<unresolved open() target>")
    elif isinstance(func, ast.Attribute) and func.attr in ("write_text", "write_bytes", "open"):
        is_w = func.attr in ("write_text", "write_bytes")
        if func.attr == "open":
            mode_val = "r"
            if node.args:
                m = resolve_str(node.args[0])
                mode_val = m if m is not None else "<dynamic>"
            for kw in node.keywords:
                if kw.arg == "mode":
                    m = resolve_str(kw.value)
                    mode_val = m if m is not None else "<dynamic>"
            is_w = (mode_val == "<dynamic>" or is_write_mode(mode_val))
        if is_w:
            target = None
            if isinstance(func.value, ast.Call) and isinstance(func.value.func, ast.Name) and func.value.func.id == "Path":
                if func.value.args:
                    target = resolve_str(func.value.args[0])
            elif isinstance(func.value, ast.Name) and func.value.id in str_vars:
                target = str_vars[func.value.id]
            if target:
                add_target(target)
            else:
                has_unresolved_write = True
                add_target(f"<unresolved .{func.attr}() target>")
    elif isinstance(func, ast.Attribute) and func.attr in ("copy", "copy2", "copyfile", "move"):
        if len(node.args) >= 2:
            target = resolve_str(node.args[1])
            if target:
                add_target(target)
            else:
                has_unresolved_write = True
                add_target(f"<unresolved .{func.attr}() target>")

allowed_exact = {expected_patch, "update.patch", "./update.patch"}
allowed_abs = {os.path.abspath(expected_patch), os.path.abspath("update.patch")}
allowed_tmp_prefixes = ["/tmp/"]
for extra_tmp in (resolved_tmp_dir, os.environ.get("PREFIX", "") + "/tmp", "/data/data/com.termux/files/usr/tmp", os.environ.get("TMPDIR", "")):
    extra_clean = extra_tmp.rstrip("/")
    if extra_clean and extra_clean != "/tmp":
        allowed_tmp_prefixes.append(extra_clean + "/")

def is_allowed_write(target_path):
    if target_path in allowed_exact:
        return True
    abs_p = os.path.abspath(target_path)
    if abs_p in allowed_abs:
        return True
    for pfx in allowed_tmp_prefixes:
        if target_path.startswith(pfx) or abs_p.startswith(pfx):
            return True
    return False

unexpected = []
for w in guessed_writes:
    if w.startswith("<unresolved"):
        unexpected.append(w)
    elif not is_allowed_write(w):
        unexpected.append(w)

for w in guessed_writes:
    print(f"WRITE:{w}")

if not guessed_writes:
    print("WARN:No explicit file write calls detected.")
    sys.exit(1)
elif unexpected or has_unresolved_write:
    print("WARN:Unexpected or unresolved file write targets detected.")
    sys.exit(1)
else:
    print("OK:All guessed file writes match expected targets.")
    sys.exit(0)
PYEOF
) || inspect_rc=$?

    local err_msg=""
    local guessed_list=()
    while IFS= read -r line; do
        case "$line" in
            ERR:*) err_msg="${line#ERR:}" ;;
            WRITE:*) guessed_list+=("${line#WRITE:}") ;;
        esac
    done <<< "$inspect_out"

    if [[ "$inspect_rc" -eq 2 ]]; then
        echo -e "${C_RED}[Invalid Python]${C_RESET} ${err_msg:-Script failed Python validation.}"
        return 1
    fi

    echo -e "${C_BOLD}Guessed file write target(s):${C_RESET}"
    if [[ "${#guessed_list[@]}" -eq 0 ]]; then
        echo -e "  ${C_YELLOW}(none detected)${C_RESET}"
    else
        for item in "${guessed_list[@]}"; do
            echo -e "  - ${C_CYAN}${item}${C_RESET}"
        done
    fi
    echo ""

    local display_tmp_dir="${resolved_tmp_dir:-/tmp}"
    if [[ "$inspect_rc" -eq 1 ]]; then
        echo -e "${C_YELLOW}[Warning]${C_RESET} Guessed file writes do not strictly match the expected targets:"
        echo -e "          1) ${C_GREEN}${expected_patch}${C_RESET}"
        echo -e "          2) ${C_GREEN}${display_tmp_dir}/...${C_RESET}"
        read -n 1 -r -p "Do you confirm running this Python script anyway? [y/N]: " confirm_unmatched
        echo ""
        if [[ ! "$confirm_unmatched" =~ ^[yY]$ ]]; then
            echo -e "${C_YELLOW}[Aborted]${C_RESET} Skipped running $(basename "$py_file")."
            return 1
        fi
    else
        echo -e "${C_GREEN}[OK]${C_RESET} Valid Python patch generator (writes match ${expected_patch} / ${display_tmp_dir}/...)."
    fi

    echo -e "${C_CYAN}[Run]${C_RESET} Executing $(basename "$py_file")..."
    if ! python3 "$py_file"; then
        echo -e "${C_RED}[Error]${C_RESET} $(basename "$py_file") exited with an error."
        return 1
    fi

    if [[ ! -s "$LOCAL_PATCH_FILE" ]]; then
        echo -e "${C_RED}[Error]${C_RESET} $(basename "$py_file") ran, but ${LOCAL_PATCH_FILE} was not created or is empty."
        return 1
    fi

    mkdir -p "$TRASH_DIR"
    cp -vf "$py_file" "${TRASH_DIR}/$(basename "$py_file").$(date +%Y%m%d_%H%M%S)"
    : > "$py_file"
    echo -e "${C_GREEN}[Generated]${C_RESET} Created ${LOCAL_PATCH_FILE} (backed up and cleared $(basename "$py_file"))."
    echo ""
    return 0
}

handle_missing_patch_fallback() {
    echo -e "${C_YELLOW}[Notice]${C_RESET} No patch file found in project folder or inbox:"
    echo -e "         Project : ${LOCAL_PATCH_FILE}"
    echo -e "         Inbox   : ${INBOX_PATCH_FILE}"
    echo ""

    if [[ -f "$GENERATOR_PY_FILE" ]] && grep -q '[^[:space:]]' "$GENERATOR_PY_FILE" 2>/dev/null; then
        local py_lines
        py_lines=$(wc -l < "$GENERATOR_PY_FILE" | tr -d '[:space:]')
        echo -e "${C_CYAN}[Fallback]${C_RESET} Found non-empty ${C_BOLD}$(basename "$GENERATOR_PY_FILE")${C_RESET} (${py_lines} lines)."
        read -n 1 -r -p "Run $(basename "$GENERATOR_PY_FILE") to generate ${PATCH_DEFAULT_NAME}? [y/N]: " run_py_ans
        echo ""
        echo ""
        if [[ "$run_py_ans" =~ ^[yY]$ ]]; then
            if validate_and_run_generator_py "$GENERATOR_PY_FILE" "$PATCH_DEFAULT_NAME"; then
                ACTIVE_PATCH_FILE="$LOCAL_PATCH_FILE"
                return 0
            fi
        fi
    else
        echo -e "${C_CYAN}[Fallback]${C_RESET} $(basename "$GENERATOR_PY_FILE") is empty or missing."
        read -n 1 -r -p "Paste the update patch generator Python code now? [y/N]: " paste_py_ans
        echo ""
        echo ""
        if [[ "$paste_py_ans" =~ ^[yY]$ ]]; then
            echo -e "${C_BOLD}Paste Python code below, then press Enter and Ctrl+D on a new line:${C_RESET}"
            echo -e "${C_DIM}--------------------------------------------------${C_RESET}"
            local pasted_code=""
            pasted_code=$(cat) || true
            echo -e "${C_DIM}--------------------------------------------------${C_RESET}"
            echo ""
            if [[ -z "${pasted_code//[[:space:]]/}" ]]; then
                echo -e "${C_YELLOW}[Aborted]${C_RESET} No Python code pasted."
                return 1
            fi
            printf '%s\n' "$pasted_code" > "$GENERATOR_PY_FILE"
            if validate_and_run_generator_py "$GENERATOR_PY_FILE" "$PATCH_DEFAULT_NAME"; then
                ACTIVE_PATCH_FILE="$LOCAL_PATCH_FILE"
                return 0
            fi
        fi
    fi

    cleanup_backup_files
    echo ""
    exit 0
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
        handle_missing_patch_fallback || exit 0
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
