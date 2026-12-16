#!/usr/bin/env bash
# patch_self.sh — Generic Safe Unified Patch Manager (see patch_self.txt for full docs)
set -Eeuo pipefail

SOURCE="${BASH_SOURCE[0]}"
while [ -h "$SOURCE" ]; do
    DIR="$(cd -P "$(dirname "$SOURCE")" &>/dev/null && pwd)"
    SOURCE="$(readlink "$SOURCE")"
    [[ $SOURCE != /* ]] && SOURCE="$DIR/$SOURCE"
done
SCRIPT_DIR="$(cd -P "$(dirname "$SOURCE")" &>/dev/null && pwd)"
PROJECT_NAME="$(basename "$SCRIPT_DIR")"
TRASH_DIR="${SCRIPT_DIR}/.trash"
HELP_FILE="${SCRIPT_DIR}/patch_self.txt"

PATCH_SOURCE_DIR="${PATCH_SOURCE_DIR:-/storage/emulated/0/Download}"
PATCH_DEFAULT_NAME="${PATCH_DEFAULT_NAME:-update.patch}"
BACKUP_SUFFIX="${PATCH_BACKUP_SUFFIX:-.orig}"
GENERATOR_PY_FILE="${SCRIPT_DIR}/tmp_generateUpdatePatch.py"
CUSTOM_PATCH_PATH=""

C_RESET="\033[0m"; C_BOLD="\033[1m"; C_RED="\033[1;31m"; C_GREEN="\033[1;32m"
C_YELLOW="\033[1;33m"; C_BLUE="\033[1;34m"; C_CYAN="\033[1;36m"; C_DIM="\033[2m"

show_patch_help() {
    if [[ -f "$HELP_FILE" ]]; then
        cat "$HELP_FILE"
    else
        echo "Usage: bash ./$(basename "${BASH_SOURCE[0]}") [-s|--source-dir <dir>] [-n|--name <filename>] [-h|--help] [custom_patch_path]"
    fi
}

while [[ "$#" -gt 0 ]]; do
    case "$1" in
        -s|--source-dir) [[ -z "${2:-}" ]] && { echo "Error: --source-dir requires a path."; exit 1; }; PATCH_SOURCE_DIR="$2"; shift 2 ;;
        -n|--name)       [[ -z "${2:-}" ]] && { echo "Error: --name requires a filename."; exit 1; }; PATCH_DEFAULT_NAME="$2"; shift 2 ;;
        -h|--help)       show_patch_help; exit 0 ;;
        -*)              echo "Unknown option: $1"; show_patch_help; exit 1 ;;
        *)               CUSTOM_PATCH_PATH="$1"; shift ;;
    esac
done

LOCAL_PATCH_FILE="${SCRIPT_DIR}/${PATCH_DEFAULT_NAME}"
INBOX_PATCH_FILE="${PATCH_SOURCE_DIR%/}/${PATCH_DEFAULT_NAME}"
ACTIVE_PATCH_FILE=""

move_to_trash() {
    local src="$1" name="${2:-$(basename "$1")}"
    [ -e "$src" ] || return 0
    mkdir -p "$TRASH_DIR"
    local dest="${TRASH_DIR}/${name}"
    [ -e "$dest" ] && dest="${TRASH_DIR}/${name}.$(date +%Y%m%d_%H%M%S)"
    echo "trash: $(basename "$src")"
    mv -f "$src" "$dest"
}

cleanup_backup_files() {
    local items=()
    mapfile -d '' items < <(find "$SCRIPT_DIR" -maxdepth 2 -path "$TRASH_DIR" -prune -o \
        -type f \( -name "*${BACKUP_SUFFIX}" -o -name "*.rej" -o -name "*.old" -o -name "*.fail" -o -name "*.trashed" \) -print0)
    if [[ "${#items[@]}" -gt 0 ]]; then
        echo -e "\n${C_CYAN}[Trash]${C_RESET} Moving ${#items[@]} artifact(s) to ${TRASH_DIR}..."
        for f in "${items[@]}"; do move_to_trash "$f"; done
    fi
}

syntax_check_scripts() {
    local files=() failed=0
    mapfile -d '' files < <(find "$SCRIPT_DIR" -maxdepth 2 -path "$TRASH_DIR" -prune -o -type f -name "*.sh" -print0)
    [[ "${#files[@]}" -eq 0 ]] && return 0
    echo -e "\n${C_BOLD}Running Bash syntax checks (bash -n)...${C_RESET}"
    for f in "${files[@]}"; do
        bash -n "$f" || { echo -e "  ${C_RED}[FAIL]${C_RESET} $(basename "$f")"; failed=1; }
    done
    [[ "$failed" -eq 0 ]] && echo -e "  ${C_GREEN}[OK]${C_RESET} All ${#files[@]} shell script(s) passed." || return 1
}

validate_and_run_generator_py() {
    local py_file="$1" expected_patch="$2" resolved_tmp=""
    command -v python3 &>/dev/null || { echo -e "${C_RED}[Error]${C_RESET} 'python3' missing. Run: pkg install python -y"; return 1; }

    if [[ ! -d "/tmp" || ! -w "/tmp" ]]; then
        for d in "${PREFIX:-}/tmp" "/data/data/com.termux/files/usr/tmp" "${TMPDIR:-}"; do
            [[ -n "$d" && -d "$d" && -w "$d" ]] && { resolved_tmp="${d%/}"; break; }
        done
    fi

    echo -e "${C_CYAN}[Inspect]${C_RESET} Validating Python syntax and file write targets..."
    local out="" rc=0
    out=$(python3 - "$py_file" "$expected_patch" "$resolved_tmp" <<'PYEOF'
import ast, os, re, sys

py_path, exp_patch, tmp_dir = sys.argv[1:4]
src = open(py_path, encoding="utf-8", errors="replace").read()
if not src.strip():
    print("ERR:File is empty."); sys.exit(2)

if tmp_dir:
    rewritten = re.sub(r'(["\'])/tmp\1', rf'\1{tmp_dir}\1', src.replace("/tmp/", tmp_dir + "/"))
    if rewritten != src:
        open(py_path, "w", encoding="utf-8").write(rewritten)
        src = rewritten
        print("REWRITTEN:1")

try:
    tree = ast.parse(src, filename=py_path)
except SyntaxError as e:
    print(f"ERR:Syntax error on line {e.lineno}: {e.msg}"); sys.exit(2)

hints = (ast.Import, ast.ImportFrom, ast.Call, ast.Assign, ast.AnnAssign, ast.With, ast.FunctionDef)
if not tree.body or not any(isinstance(n, hints) for n in ast.walk(tree)):
    print("ERR:No executable Python statements found."); sys.exit(2)

svars = {t.id: n.value.value for n in ast.walk(tree) if isinstance(n, ast.Assign)
         and isinstance(n.value, ast.Constant) and isinstance(n.value.value, str)
         for t in n.targets if isinstance(t, ast.Name)}

def res(n):
    if isinstance(n, ast.Constant) and isinstance(n.value, str): return n.value
    if isinstance(n, ast.Name): return svars.get(n.id)
    if isinstance(n, ast.JoinedStr):
        return "".join(v.value if isinstance(v, ast.Constant) else (res(v.value) or "<expr>") for v in n.values)
    if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and n.func.attr == "join" and n.args:
        return "/".join(res(a) or "<expr>" for a in n.args)
    return None

def wmode(m): return m is None or any(c in m for c in "wax+")

writes, unresolved = [], False
add = lambda v: writes.append(v) if v not in writes else None

for n in ast.walk(tree):
    if not isinstance(n, ast.Call): continue
    fn = n.func
    if isinstance(fn, ast.Name) and fn.id == "open":
        m = res(n.args[1]) if len(n.args) >= 2 else "r"
        for kw in n.keywords: m = res(kw.value) if kw.arg == "mode" else m
        if wmode(m):
            t = res(n.args[0]) if n.args else None
            add(t) if t else (globals().update(unresolved=True), add("<unresolved open()>"))
    elif isinstance(fn, ast.Attribute) and fn.attr in ("write_text", "write_bytes", "open"):
        is_w = fn.attr != "open"
        if fn.attr == "open":
            m = res(n.args[0]) if n.args else "r"
            for kw in n.keywords: m = res(kw.value) if kw.arg == "mode" else m
            is_w = wmode(m)
        if is_w:
            t = res(fn.value.args[0]) if isinstance(fn.value, ast.Call) and getattr(fn.value.func, "id", "") == "Path" and fn.value.args else (svars.get(fn.value.id) if isinstance(fn.value, ast.Name) else None)
            add(t) if t else (globals().update(unresolved=True), add(f"<unresolved .{fn.attr}()>"))
    elif isinstance(fn, ast.Attribute) and fn.attr in ("copy", "copy2", "copyfile", "move") and len(n.args) >= 2:
        t = res(n.args[1])
        add(t) if t else (globals().update(unresolved=True), add(f"<unresolved .{fn.attr}()>"))

exact = {exp_patch, "update.patch", "./update.patch"}
abs_ok = {os.path.abspath(p) for p in exact}
pfxs = ["/tmp/"] + [p.rstrip("/") + "/" for p in (tmp_dir, os.environ.get("PREFIX", "") + "/tmp", "/data/data/com.termux/files/usr/tmp", os.environ.get("TMPDIR", "")) if p.rstrip("/") not in ("", "/tmp")]

ok = lambda p: p in exact or os.path.abspath(p) in abs_ok or any(p.startswith(x) or os.path.abspath(p).startswith(x) for x in pfxs)
bad = [w for w in writes if w.startswith("<unresolved") or not ok(w)]
for w in writes: print(f"WRITE:{w}")
sys.exit(0 if writes and not bad and not unresolved else 1)
PYEOF
) || rc=$?

    local err_msg="" guessed=()
    while IFS= read -r line; do
        case "$line" in
            REWRITTEN:1) echo -e "${C_YELLOW}[Termux]${C_RESET} /tmp is read-only; rewrote /tmp paths to ${resolved_tmp}." ;;
            ERR:*)       err_msg="${line#ERR:}" ;;
            WRITE:*)     guessed+=("${line#WRITE:}") ;;
        esac
    done <<< "$out"

    [[ "$rc" -eq 2 ]] && { echo -e "${C_RED}[Invalid Python]${C_RESET} ${err_msg:-Validation failed.}"; return 1; }

    echo -e "${C_BOLD}Guessed file write target(s):${C_RESET}"
    if [[ "${#guessed[@]}" -eq 0 ]]; then echo -e "  ${C_YELLOW}(none detected)${C_RESET}"; else for i in "${guessed[@]}"; do echo -e "  - ${C_CYAN}${i}${C_RESET}"; done; fi

    local disp_tmp="${resolved_tmp:-/tmp}"
    if [[ "$rc" -eq 1 ]]; then
        echo -e "\n${C_YELLOW}[Warning]${C_RESET} Targets differ from expected (${C_GREEN}${expected_patch}${C_RESET}, ${C_GREEN}${disp_tmp}/...${C_RESET})."
        read -n 1 -r -p "Run this Python script anyway? [y/N]: " ans; echo ""
        [[ "$ans" =~ ^[yY]$ ]] || { echo -e "${C_YELLOW}[Aborted]${C_RESET} Skipped $(basename "$py_file")."; return 1; }
    else
        echo -e "${C_GREEN}[OK]${C_RESET} Writes match ${expected_patch} / ${disp_tmp}/...\n"
    fi

    echo -e "${C_CYAN}[Run]${C_RESET} Executing $(basename "$py_file")..."
    python3 "$py_file" || { echo -e "${C_RED}[Error]${C_RESET} $(basename "$py_file") exited with error."; return 1; }
    [[ -s "$LOCAL_PATCH_FILE" ]] || { echo -e "${C_RED}[Error]${C_RESET} ${LOCAL_PATCH_FILE} not created or empty."; return 1; }

    mkdir -p "$TRASH_DIR"
    cp -vf "$py_file" "${TRASH_DIR}/$(basename "$py_file").$(date +%Y%m%d_%H%M%S)"
    : > "$py_file"
    echo -e "${C_GREEN}[Generated]${C_RESET} Created ${LOCAL_PATCH_FILE} (archived & cleared $(basename "$py_file")).\n"
}

handle_missing_patch_fallback() {
    echo -e "${C_YELLOW}[Notice]${C_RESET} No patch found in project (${LOCAL_PATCH_FILE}) or inbox (${INBOX_PATCH_FILE}).\n"
    if [[ -f "$GENERATOR_PY_FILE" ]] && grep -q '[^[:space:]]' "$GENERATOR_PY_FILE" 2>/dev/null; then
        read -n 1 -r -p "Run non-empty $(basename "$GENERATOR_PY_FILE") ($(wc -l < "$GENERATOR_PY_FILE" | tr -d ' ') lines)? [y/N]: " ans; echo -e "\n"
        [[ "$ans" =~ ^[yY]$ ]] && validate_and_run_generator_py "$GENERATOR_PY_FILE" "$PATCH_DEFAULT_NAME" && { ACTIVE_PATCH_FILE="$LOCAL_PATCH_FILE"; return 0; }
    else
        read -n 1 -r -p "$(basename "$GENERATOR_PY_FILE") is empty. Paste Python generator code now? [y/N]: " ans; echo -e "\n"
        if [[ "$ans" =~ ^[yY]$ ]]; then
            echo -e "${C_BOLD}Paste Python code, then press Enter + Ctrl+D:${C_RESET}\n${C_DIM}--------------------------------------------------${C_RESET}"
            local code; code=$(cat) || true
            echo -e "${C_DIM}--------------------------------------------------${C_RESET}\n"
            [[ -z "${code//[[:space:]]/}" ]] && { echo -e "${C_YELLOW}[Aborted]${C_RESET} Nothing pasted."; return 1; }
            printf '%s\n' "$code" > "$GENERATOR_PY_FILE"
            validate_and_run_generator_py "$GENERATOR_PY_FILE" "$PATCH_DEFAULT_NAME" && { ACTIVE_PATCH_FILE="$LOCAL_PATCH_FILE"; return 0; }
        fi
    fi
    cleanup_backup_files; exit 0
}

collect_candidate_patches() {
    local stem="${PATCH_DEFAULT_NAME%.*}" ext=""
    [[ "$PATCH_DEFAULT_NAME" == *.* ]] && ext=".${PATCH_DEFAULT_NAME##*.}"
    local hits=()
    mapfile -d '' hits < <(
        find "$SCRIPT_DIR" -maxdepth 1 -type f \( -name "$PATCH_DEFAULT_NAME" -o -name "${stem} (*)${ext}" \) -print0 2>/dev/null || true
        if [[ -d "${PATCH_SOURCE_DIR%/}" ]]; then
            find "${PATCH_SOURCE_DIR%/}" -maxdepth 1 -type f \( -name "$PATCH_DEFAULT_NAME" -o -name "${stem} (*)${ext}" \) -print0 2>/dev/null || true
        fi
    )
    CANDIDATE_PATCHES=()
    if [[ "${#hits[@]}" -gt 0 ]]; then
        mapfile -d '' CANDIDATE_PATCHES < <(
            for f in "${hits[@]}"; do printf '%015d\t%s\0' "$(stat -c '%Y' "$f" 2>/dev/null || echo 0)" "$f"; done | sort -z -k1,1n | cut -z -f2-
        )
    fi
}

stage_patch_file() {
    if [[ "$(dirname "$1")" == "$SCRIPT_DIR" ]]; then
        ACTIVE_PATCH_FILE="$1"
        echo -e "${C_CYAN}[Staged]${C_RESET} Using patch in project: ${ACTIVE_PATCH_FILE}\n"
    else
        echo -e "${C_CYAN}[Import]${C_RESET} Moving patch from inbox..."
        mv -vf "$1" "$LOCAL_PATCH_FILE"
        ACTIVE_PATCH_FILE="$LOCAL_PATCH_FILE"; echo ""
    fi
}

cd "$SCRIPT_DIR"
echo -e "\n${C_BLUE}==================================================\n${C_BOLD}  ${PROJECT_NAME} — Generic Safe Patch Manager\n${C_BLUE}==================================================${C_RESET}"
echo -e "  Project : ${C_CYAN}${SCRIPT_DIR}${C_RESET}\n  Inbox   : ${C_CYAN}${PATCH_SOURCE_DIR}${C_RESET}\n${C_BLUE}--------------------------------------------------${C_RESET}\n"
command -v patch &>/dev/null || { echo -e "${C_RED}[Error]${C_RESET} GNU 'patch' missing. Run: pkg install patch -y"; exit 1; }

if [[ -n "$CUSTOM_PATCH_PATH" ]]; then
    [[ -f "$CUSTOM_PATCH_PATH" ]] || { echo -e "${C_YELLOW}[Notice]${C_RESET} Not found: ${CUSTOM_PATCH_PATH}"; exit 0; }
    ACTIVE_PATCH_FILE="$CUSTOM_PATCH_PATH"
else
    CANDIDATE_PATCHES=(); collect_candidate_patches
    if [[ "${#CANDIDATE_PATCHES[@]}" -eq 0 ]]; then
        handle_missing_patch_fallback || exit 0
    elif [[ "${#CANDIDATE_PATCHES[@]}" -eq 1 ]]; then
        stage_patch_file "${CANDIDATE_PATCHES[0]}"
    else
        echo -e "${C_YELLOW}[Multiple Patches]${C_RESET} Found ${#CANDIDATE_PATCHES[@]} patches (oldest -> newest):"
        for i in "${!CANDIDATE_PATCHES[@]}"; do
            p="${CANDIDATE_PATCHES[$i]}"; tag="inbox"; [[ "$(dirname "$p")" == "$SCRIPT_DIR" ]] && tag="project"
            echo -e "  ${C_CYAN}[$((i+1))]${C_RESET} $(basename "$p") (${tag}, $(wc -c < "$p" | tr -d ' ')B, $(date -r "$p" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo '?'))"
        done
        echo -e "\n  [o] Apply oldest   [d] Trash oldest   [a] Trash ALL   [q] Quit\n"
        read -n 1 -r -p "Choose [o/d/a/q]: " ans; echo -e "\n"
        case "$ans" in
            [oO]) stage_patch_file "${CANDIDATE_PATCHES[0]}" ;;
            [dD]) move_to_trash "${CANDIDATE_PATCHES[0]}" "$(basename "${CANDIDATE_PATCHES[0]}").trashed"; exit 0 ;;
            [aA]) for p in "${CANDIDATE_PATCHES[@]}"; do move_to_trash "$p" "$(basename "$p").trashed"; done; exit 0 ;;
            *)    echo -e "${C_YELLOW}[Aborted]${C_RESET} No changes made."; exit 0 ;;
        esac
    fi
fi

echo -e "Active Patch : ${C_BOLD}${ACTIVE_PATCH_FILE}${C_RESET} ($(wc -c < "$ACTIVE_PATCH_FILE" | tr -d ' ') bytes, $(wc -l < "$ACTIVE_PATCH_FILE" | tr -d ' ') lines)\n"
read -t 3 -n 1 -r -p "Discard/trash this patch before checking? (3s) [y/N]: " trash_now || true
if [[ "$trash_now" =~ ^[yY]$ ]]; then
    echo ""; move_to_trash "$ACTIVE_PATCH_FILE" "$(basename "$ACTIVE_PATCH_FILE").trashed"; exit 0
fi

grep -q $'\r' "$ACTIVE_PATCH_FILE" 2>/dev/null && { echo -e "\n${C_YELLOW}[Notice]${C_RESET} Stripping CRLF..."; sed -i 's/\r$//' "$ACTIVE_PATCH_FILE"; }

echo -e "\n${C_BOLD}1. Previewing affected files:${C_RESET}"
grep -E '^(\+\+\+|---) ' "$ACTIVE_PATCH_FILE" | sed 's/^/   /' || true

echo -e "\n${C_BOLD}2. Running dry-run verification...${C_RESET}\n${C_DIM}--------------------------------------------------${C_RESET}"
if patch -p1 --dry-run < "$ACTIVE_PATCH_FILE"; then
    echo -e "${C_DIM}--------------------------------------------------${C_RESET}\n${C_GREEN}[SUCCESS]${C_RESET} Dry-run passed.\n"
    read -n 1 -r -p "Apply this patch now? [y/N]: " apply_ans; echo ""
    if [[ "$apply_ans" =~ ^[yY]$ ]]; then
        if patch -p1 -b -z "$BACKUP_SUFFIX" < "$ACTIVE_PATCH_FILE"; then
            chmod +x "${SCRIPT_DIR}"/*.sh 2>/dev/null || true
            move_to_trash "$ACTIVE_PATCH_FILE" "$(basename "$ACTIVE_PATCH_FILE").old"
            syntax_check_scripts
            cleanup_backup_files
            echo -e "\n${C_GREEN}==================================================\n  Patch applied successfully!\n==================================================${C_RESET}\n"
        else
            echo -e "${C_RED}[ERROR]${C_RESET} Patch failed mid-way! Cleaning up..."
            cleanup_backup_files; exit 1
        fi
    else
        echo -e "${C_YELLOW}[Aborted]${C_RESET} Kept at: ${ACTIVE_PATCH_FILE}\n"
    fi
else
    echo -e "${C_DIM}--------------------------------------------------${C_RESET}\n${C_RED}[FAILED]${C_RESET} Dry-run conflicts detected!\n"
    move_to_trash "$ACTIVE_PATCH_FILE" "$(basename "$ACTIVE_PATCH_FILE").fail"
    cleanup_backup_files
    echo -e "${C_RED}Quarantined in:${C_RESET} ${TRASH_DIR}/$(basename "$ACTIVE_PATCH_FILE").fail\n"
    exit 1
fi
