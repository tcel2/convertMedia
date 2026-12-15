#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a trash library core component and must be sourced."
    exit 1
fi

export DRY_RUN_MODE=${DRY_RUN_MODE:-false}

archive_to_trash() {
    local target_file="$1"
    local rel_dir
    rel_dir=$(dirname "$target_file")
    
    if [ "$DRY_RUN_MODE" = true ]; then
        echo "  [Dry-Run] Would move: $target_file -> ${TRASH_DIR}/${target_file}"
        return
    fi
    
    mkdir -p "${TRASH_DIR}/${rel_dir}"
    mv "$target_file" "${TRASH_DIR}/${target_file}"
    if command -v record_media_scan_path &> /dev/null; then
        record_media_scan_path "$target_file"
    fi
}
