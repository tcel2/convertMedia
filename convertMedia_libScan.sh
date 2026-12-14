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

    # Build explicit non-ledger matching target files checklist search matrix
    # FIXED: Added exclusion parameter for files already appended with _cvMkeepBest
    local find_args=( . "${depth_args[@]}" -type f \( -iname "*.gif" -o -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" \
                             -o -iname "*.bmp" -o -iname "*.tiff" -o -iname "*.tif" -o -iname "*.tga" \) \
                             ! -name "*_cvMkeepBest.*" \
                             ! -name "*.convertMedia_info.txt" ! -name "*.convertMedia_KEEP.txt" ! -name "$log_file" \
                             ! -path "./${trash_dir}/*" -print0 )

    # Execute search and read directly into an array output
    local discovered_files=()
    while IFS= read -r -d '' file; do
        discovered_files+=("$file")
    done < <(find "${find_args[@]}")
    
    # Return serial string structure to safe wrapper array mappings
    printf '%s\n' "${discovered_files[@]}"
}
