#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a retroactive keep-ledger repair component and must be sourced."
    exit 1
fi

execute_fix_keep_sweep() {
    echo -e "\033[1;34m=========================================\033[0m"
    echo -e "  RETROACTIVE ORIGINAL FILE REPAIR SWEEP (--fixkeep)"
    echo -e "  Scan Scope: $( [ "${RECURSIVE_MODE:-false}" = true ] && echo "\033[36mRecursive\033[0m" || echo "\033[33mCurrent directory only\033[0m" )"
    echo -e "\033[1;34m=========================================\033[0m"
    echo "Scanning work folders for legacy KEEP ledgers..."

    local depth_args=()
    if [ "${RECURSIVE_MODE:-false}" != true ]; then
        depth_args=(-maxdepth 1)
    fi

    local find_keep=( . "${depth_args[@]}" -type f -name "*.convertMedia_KEEP.txt" ! -path "./${TRASH_DIR}/*" -print0 )
    local keep_files=()
    mapfile -d '' keep_files < <(find "${find_keep[@]}")

    local fix_count=0
    local keep_path source_file base ext renamed_file

    for keep_path in "${keep_files[@]}"; do
        if [ ! -f "$keep_path" ]; then continue; fi
        
        # Extract metadata from ledger setup
        source_file=$(grep "^source_file" "$keep_path" | cut -d':' -f2- | xargs)
        
        # Skip if the path is already flagged/renamed or doesn't exist
        if [[ "$source_file" == *"_cvMkeepBest"* || "$source_file" == *"_original."* ]]; then continue; fi
        if [ ! -f "$source_file" ]; then continue; fi

        ext="${source_file##*.}"
        base="${source_file%.*}"
        renamed_file="${base}_cvMkeepBest.${ext}"

        if [ -f "$source_file" ]; then
            echo -e "  \033[32m[Renaming Original]\033[0m $source_file -> $(basename "$renamed_file")"
            mv "$source_file" "$renamed_file"
            if command -v record_media_scan_path &> /dev/null; then
                record_media_scan_path "$source_file"
                record_media_scan_path "$renamed_file"
            fi
            
            # Rewrite ledger to synchronize reference points
            sed -i "s|^source_file.*|source_file    : $renamed_file|g" "$keep_path"
            
            # Rename the sidecar file ledger itself to maintain proximity to asset
            mv "$keep_path" "${renamed_file}.convertMedia_KEEP.txt"
            touch -r "$renamed_file" "${renamed_file}.convertMedia_KEEP.txt"
            
            fix_count=$((fix_count + 1))
        fi
    done

    echo -e "\033[1;34m-----------------------------------------\033[0m"
    echo -e " \033[1;32mExecution Complete!\033[0m Retroactively updated \033[1m$fix_count\033[0m assets to match configuration requirements."
    echo -e "\033[1;34m=========================================\033[0m"
}
