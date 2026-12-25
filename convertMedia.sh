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

# Handle --patch-self early before media dependency/log checks
for arg in "$@"; do
    if [[ "$arg" == "--patch-self" ]]; then
        PATCH_SELF_SCRIPT="${SCRIPT_DIR}/patch_self.sh"
        if [ ! -f "$PATCH_SELF_SCRIPT" ]; then
            echo "Error: Missing patch manager at $PATCH_SELF_SCRIPT"
            exit 1
        fi
        shift_args=()
        for a in "$@"; do
            [[ "$a" != "--patch-self" ]] && shift_args+=("$a")
        done
        exec bash "$PATCH_SELF_SCRIPT" "${shift_args[@]}"
    fi
done

# Define Library Paths
CFG_FILE="${SCRIPT_DIR}/convertMedia_libCfg.sh"
LOG_MOD="${SCRIPT_DIR}/convertMedia_libLog.sh"
ENG_FILE="${SCRIPT_DIR}/convertMedia_libEngine.sh"
LIB_FILE="${SCRIPT_DIR}/convertMedia_libCore.sh"
MSG_FILE="${SCRIPT_DIR}/convertMedia_libMsg.sh"
DBG_FILE="${SCRIPT_DIR}/convertMedia_libDebugInfo.sh"
FRMT_FILE="${SCRIPT_DIR}/convertMedia_libFormat.sh"
FINL_FILE="${SCRIPT_DIR}/convertMedia_libFinalize.sh"
META_FILE="${SCRIPT_DIR}/convertMedia_libMetadata.sh"
SIDE_FILE="${SCRIPT_DIR}/convertMedia_libSidecar.sh"
SCAN_FILE="${SCRIPT_DIR}/convertMedia_libScan.sh" # <-- New File Integrated
WEBP_FILE_MOD="${SCRIPT_DIR}/convertMedia_libWebp.sh"

# Split Trash Architecture Module Components
TRSH_CORE="${SCRIPT_DIR}/convertMedia_libTrashCore.sh"
TRSH_AVIF="${SCRIPT_DIR}/convertMedia_libTrashPost.sh"
TRSH_BIGG="${SCRIPT_DIR}/convertMedia_libTrashBigger.sh"
FIXK_FILE="${SCRIPT_DIR}/convertMedia_libFixKeep.sh"

# Validate all runtime dependency components are physically present
for f in "$CFG_FILE" "$LOG_MOD" "$ENG_FILE" "$LIB_FILE" "$MSG_FILE" "$DBG_FILE" "$FRMT_FILE" "$FINL_FILE" "$TRSH_CORE" "$TRSH_AVIF" "$TRSH_BIGG" "$FIXK_FILE" "$META_FILE" "$SIDE_FILE" "$SCAN_FILE" "$WEBP_FILE_MOD"; do
    if [ ! -f "$f" ]; then
        echo "Fatal Error: Missing critical library component at $f"
        exit 1
    fi
done

# Source fully decoupled environment libraries
source "$CFG_FILE"
source "$LOG_MOD"
source "$ENG_FILE"
source "$LIB_FILE"
source "$MSG_FILE"
source "$DBG_FILE"
source "$FRMT_FILE"
source "$FINL_FILE"
source "$TRSH_CORE"
source "$TRSH_AVIF"
source "$TRSH_BIGG"
source "$FIXK_FILE"
source "$META_FILE"
source "$SIDE_FILE"
source "$SCAN_FILE"
source "$WEBP_FILE_MOD"

# Handle --dbg-env-info early before verify_dependencies or initialize_log
for arg in "$@"; do
    if [[ "$arg" == "--dbg-env-info" ]]; then
        print_dbg_env_info "$SCRIPT_DIR"
        exit 0
    fi
done

trap cleanup_handler SIGINT SIGTERM
verify_dependencies
initialize_log

DELETE_ORIGINALS=false
TRASH_MODE_ONLY=false
TRASH_BIGGER_ONLY=false
TRASH_AVIF_ONLY=false
FIX_KEEP_ONLY=false
DISABLE_AVIF=false
KEEP_ALL_CONVERSIONS=false
RECURSIVE_MODE=false

# Intercept and map parameter configuration flags
while [[ "$#" -gt 0 ]]; do
    case "$1" in
        -r|--recursive)     export RECURSIVE_MODE=true; shift ;;
        -d|--delete)        DELETE_ORIGINALS=true; shift ;;
        --trash)            TRASH_MODE_ONLY=true; shift ;;
        --trash-bigger)     TRASH_BIGGER_ONLY=true; shift ;;
        --trash-avif)       TRASH_AVIF_ONLY=true; shift ;;
        --fixkeep)          FIX_KEEP_ONLY=true; shift ;;
        --no-avif)          DISABLE_AVIF=true; shift ;;
        --no-tts)           export ENABLE_TTS=false; shift ;;
        --keep-all)         KEEP_ALL_CONVERSIONS=true; shift ;;
        --ignore-big-webp)  export IGNORE_BIG_WEBP=true; shift ;;
        -W|--big-webp-deepscan) export BIG_WEBP_DEEPSCAN=true; shift ;;
        --dry-run)          export DRY_RUN_MODE=true; shift ;;
        --dbg-env-info)     print_dbg_env_info "$SCRIPT_DIR"; exit 0 ;;
        -h|--help)          show_help; exit 0 ;;
        *)                  echo "Unknown option: $1"; show_help; exit 1 ;;
    esac
done

# Pipeline Standalone Command Routing Blocks
if [ "$TRASH_MODE_ONLY" = true ]; then execute_trash_sweep_generic; flush_termux_media_scan; exit 0; fi
if [ "$TRASH_BIGGER_ONLY" = true ]; then execute_trash_bigger_sweep; flush_termux_media_scan; exit 0; fi
if [ "$TRASH_AVIF_ONLY" = true ]; then execute_trash_avif_sweep; flush_termux_media_scan; exit 0; fi
if [ "$FIX_KEEP_ONLY" = true ]; then execute_fix_keep_sweep; flush_termux_media_scan; exit 0; fi

print_startup_banner "$MIN_SAVINGS_PERCENT" "$DELETE_ORIGINALS" "$LOG_FILE"

# Map target items using our scanning library module
files=()
while IFS= read -r line; do
    [[ -n "$line" ]] && files+=("$line")
done < <(discover_target_assets "$TRASH_DIR" "$LOG_FILE")

TOTAL_FILES=${#files[@]}
if [ "$TOTAL_FILES" -eq 0 ]; then echo "No media found to optimize."; exit 0; fi
print_scan_results "$TOTAL_FILES"

CURRENT_INDEX=0
START_BATCH_TIME=$(date +%s)

# Master Optimization File Iterator Loop (Strictly Sequential)
for file in "${files[@]}"; do
    CURRENT_INDEX=$((CURRENT_INDEX + 1))
    FILENAME="${file%.*}"
    AVIF_FILE="${FILENAME}.avif"
    if [[ "${file,,}" == *.webp ]]; then
        WEBP_FILE="${FILENAME}.tmp.webp"
    else
        WEBP_FILE="${FILENAME}.webp"
    fi
    INFO_FILE="${file}.convertMedia_info.txt"
    KEEP_FILE="${file}.convertMedia_KEEP.txt"
    
    echo "-----------------------------------------"
    if [ -f "$INFO_FILE" ]; then print_skip_hint "$CURRENT_INDEX" "$TOTAL_FILES" "$INFO_FILE"; continue; fi
    if [ -f "$KEEP_FILE" ]; then print_skip_hint "$CURRENT_INDEX" "$TOTAL_FILES" "$KEEP_FILE"; continue; fi
    
    log_message "[Probing Media Type]"
    REAL_FORMAT=$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of default=noprint_wrappers=1:nokey=1 "$file" || echo "unknown")
    print_processing_status "$CURRENT_INDEX" "$TOTAL_FILES" "$file" "$REAL_FORMAT"
    
    START_FILE_TIME=$(date +%s)
    SOURCE_META_JSON="${FILENAME}_metadata.json"
    extract_source_metadata_json "$file" "$SOURCE_META_JSON"
    ORIG_SIZE=$(wc -c < "$file" | tr -d '[:space:]')
    THRESHOLD_SIZE=$(( ORIG_SIZE * (100 - MIN_SAVINGS_PERCENT) / 100 ))
    log_message "--- Optimizing: $file [Format: $REAL_FORMAT] ---"
    
    WEBP_SIZE=0
    WEBP_LOG_SIZE="N/A"
    if [[ "$REAL_FORMAT" != "gif" ]]; then
        WEBP_SIZE=$(encode_webp "$file" "$WEBP_FILE")
        WEBP_LOG_SIZE="$WEBP_SIZE"
    fi

    if [ "$KEEP_ALL_CONVERSIONS" = true ]; then
        AVIF_CEILING_SIZE=$THRESHOLD_SIZE
    else
        AVIF_CEILING_SIZE=$(( (WEBP_SIZE > 0 && WEBP_SIZE < THRESHOLD_SIZE) ? WEBP_SIZE : THRESHOLD_SIZE ))
    fi

    AVIF_SIZE=0
    AVIF_LOG_SIZE="N/A"
    resolve_format_constraints "$REAL_FORMAT" "$file"
    if [ "$DISABLE_AVIF" = true ]; then
        log_message "[Engine Notice] AVIF disabled."; AVIF_LOG_SIZE="DISABLED"
    elif [ "${FORCE_WEBP_ONLY:-false}" = true ]; then
        echo " [Format Policy] Transparent still image detected -> forcing WebP-only (skipping AVIF)."
        log_message "[Engine Notice] Transparent still image detected; forcing WebP-only (AVIF skipped)."
        AVIF_LOG_SIZE="SKIPPED_ALPHA"
    else
        AVIF_SIZE=$(encode_avif "$file" "$AVIF_FILE" "$TARGET_CRF")
        AVIF_LOG_SIZE="$AVIF_SIZE"
        
        if [ "$AVIF_SIZE" -ge "$AVIF_CEILING_SIZE" ]; then
            log_message "[Engine Hint] AVIF size exceeded ceiling. Discarding."; rm -f "$AVIF_FILE"; AVIF_SIZE=0
            export CURRENT_AVIF_FILE=""
        else
            if [ -f "$AVIF_FILE" ]; then
                AVIF_SIZE=$(wc -c < "$AVIF_FILE" | tr -d '[:space:]')
                AVIF_LOG_SIZE="$AVIF_SIZE"
            else
                AVIF_SIZE=0
            fi
        fi
    fi
    
    # Delegate tracking properties to formatting evaluation finalizer
    evaluate_and_finalize_winners "$file" "$REAL_FORMAT" "$ORIG_SIZE" "$THRESHOLD_SIZE" "$AVIF_FILE" "$WEBP_FILE" \
                                   "$AVIF_SIZE" "$WEBP_SIZE" "$AVIF_LOG_SIZE" "$WEBP_LOG_SIZE" "$INFO_FILE" "$KEEP_FILE" \
                                   "$DELETE_ORIGINALS" "$KEEP_ALL_CONVERSIONS"
    
    cleanup_source_metadata_json "$SOURCE_META_JSON"
    export CURRENT_AVIF_FILE=""
    export CURRENT_WEBP_FILE=""
    FILE_DURATION=$(( $(date +%s) - START_FILE_TIME ))
    calculate_eta "$START_BATCH_TIME" "$CURRENT_INDEX" "$TOTAL_FILES"
    echo " Processed in ${FILE_DURATION}s."
done

TOTAL_DURATION=$(( $(date +%s) - START_BATCH_TIME ))
print_final_summary "$TOTAL_FILES" "$((TOTAL_DURATION / 60))" "$((TOTAL_DURATION % 60))"
flush_termux_media_scan
notify_tts_completion "$TOTAL_DURATION"
prompt_post_conversion_trash "$DELETE_ORIGINALS" "$RECURSIVE_MODE"
