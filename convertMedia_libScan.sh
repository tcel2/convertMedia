#!/usr/bin/env bash

# Prevent direct execution
if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a scanning library component and must be sourced."
    exit 1
fi

# Multi-Format Target File Matrix Dissector
discover_target_assets() {
    local trash_dir="$1"
    local log_file="$2"
    
    local depth_args=()
    if [ "${RECURSIVE_MODE:-false}" != true ]; then
        depth_args=(-maxdepth 1)
    fi

    local ext_args=( -iname "*.gif" -o -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png"
                     -o -iname "*.bmp" -o -iname "*.tiff" -o -iname "*.tif" -o -iname "*.tga" )
    if [ "${IGNORE_BIG_WEBP:-false}" != true ]; then
        ext_args+=( -o -iname "*.webp" )
    fi

    # Build explicit non-ledger matching target files checklist search matrix
    local find_args=( . "${depth_args[@]}" -type f \( "${ext_args[@]}" \) \
                             ! -name "*_cvMkeepBest.*" \
                             ! -name "*_original.webp" \
                             ! -name "*.convertMedia_info.txt" ! -name "*.convertMedia_KEEP.txt" ! -name "$log_file" \
                             ! -path "./${trash_dir}/*" -print0 )

    # Execute search and read directly into an array output
    local discovered_files=()
    local ext_lower
    local checked_count=0
    local matched_count=0
    while IFS= read -r -d '' file; do
        checked_count=$((checked_count + 1))
        ext_lower="${file##*.}"
        ext_lower="${ext_lower,,}"
        if [[ "$ext_lower" == "webp" ]]; then
            if command -v is_webp_bloated_candidate &> /dev/null; then
                if ! is_webp_bloated_candidate "$file"; then
                    printf '\r  Scanning... checked: %d | queued: %d\033[K' "$checked_count" "$matched_count" >&2
                    continue
                fi
                matched_count=$((matched_count + 1))
                printf '\r\033[K  [WEBP QUEUED] %s -> %s\n' "$file" "${WEBP_BLOAT_REASON:-bloated}" >&2
                printf '\r  Scanning... checked: %d | queued: %d\033[K' "$checked_count" "$matched_count" >&2
                discovered_files+=("$file")
                continue
            fi
        fi
        matched_count=$((matched_count + 1))
        printf '\r  Scanning... checked: %d | queued: %d\033[K' "$checked_count" "$matched_count" >&2
        discovered_files+=("$file")
    done < <(find "${find_args[@]}")
    
    if [ "$checked_count" -gt 0 ]; then
        printf '\r\033[K' >&2
    fi

    # Return serial string structure to safe wrapper array mappings
    printf '%s\n' "${discovered_files[@]}"
}
