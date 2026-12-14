#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a metadata library component and must be sourced."
    exit 1
fi

# Apply standard description metadata while copying original tags safely
apply_conversion_metadata() {
    local source_file="$1"
    local target_file="$2"
    local description="$3"

    # Ensure exiftool exists before executing
    if command -v exiftool &> /dev/null; then
        local err_output
        
        if [ "${IGNORE_ORIG_METADATA:-false}" = true ]; then
            # FIXED: Added || true to completely isolate non-zero warning exit statuses from triggering set -e
            err_output=$(exiftool -overwrite_original "-XMP:Description=$description" "$target_file" 2>&1) || true
        else
            # FIXED: Added || true to safely swallow structural chunk mismatch warnings across different containers
            err_output=$(exiftool -overwrite_original -tagsFromFile "$source_file" -all:all "-XMP:Description=$description" "$target_file" 2>&1) || true
        fi

        # We manually inspect the string output instead of trusting $? since warnings trigger bad exit codes
        if [[ "$err_output" =~ "Error" || "$err_output" =~ "fail" ]]; then
            echo -e "  \033[1;33m[Metadata Warning]\033[0m Failed to copy original attributes into $(basename "$target_file")."
            echo -e "                     Reason: $(echo "$err_output" | head -n 1)"
            echo -e "                     Skipping metadata preservation; asset conversion remains valid."
            return 0
        fi
    fi
}

# Fetch the XMP Description field safely for trash validation auditing
get_metadata_description() {
    local target_file="$1"
    if command -v exiftool &> /dev/null; then
        # FIXED: Isolated via || echo "" to guarantee safe execution loop context
        exiftool -q -q -s3 -XMP:Description "$target_file" 2>/dev/null || echo ""
    else
        echo ""
    fi
}

# Verify that the custom tool stamp exists in the file metadata
validate_metadata_stamp() {
    local target_file="$1"
    local expected_stamp="Created with convertMedia.sh"
    local actual_desc
    
    actual_desc=$(get_metadata_description "$target_file")
    if [[ ! "$actual_desc" =~ "$expected_stamp" ]]; then
        return 1
    fi
    return 0
}
