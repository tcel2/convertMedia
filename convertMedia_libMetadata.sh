#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a metadata library component and must be sourced."
    exit 1
fi

# Build XMP:Description payload wrapping stamp + compact single-line JSON in deterministic markers
build_xmp_metadata_payload() {
    local stamp_text="$1"
    local json_file="$2"
    local compact_json="{}"

    if [[ -n "$json_file" && -f "$json_file" && -s "$json_file" ]]; then
        compact_json=$(tr -d '\n\r' < "$json_file")
    fi

    printf '[convertMedia:meta:v1|%s]%s[/convertMedia:meta]' "$stamp_text" "$compact_json"
}

# Apply native tags + encapsulated lossless JSON inside XMP:Description, then verify & manage sidecar
apply_conversion_metadata() {
    local source_file="$1"
    local target_file="$2"
    local description="$3"
    local source_json="${4:-}"

    if ! command -v exiftool &> /dev/null; then
        finalize_metadata_sidecar "$source_json" "$target_file" false
        return 0
    fi

    local err_output
    local verified=false

    if [ "${IGNORE_ORIG_METADATA:-false}" = true ]; then
        err_output=$(exiftool -overwrite_original "-XMP:Description=$description" "$target_file" 2>&1) || true
        if [[ ! "$err_output" =~ "Error" && ! "$err_output" =~ "fail" ]] && validate_metadata_stamp "$target_file"; then
            verified=true
        fi
        return 0
    fi

    local xmp_payload
    xmp_payload=$(build_xmp_metadata_payload "$description" "$source_json")

    local tmp_arg_file
    tmp_arg_file=$(mktemp)
    printf -- '-XMP:Description=%s\n' "$xmp_payload" > "$tmp_arg_file"

    err_output=$(exiftool -overwrite_original -tagsFromFile "$source_file" -all:all \
        --ThumbnailImage --PreviewImage --JpgFromRaw --OtherImage \
        -@ "$tmp_arg_file" "$target_file" 2>&1) || true
    rm -f "$tmp_arg_file"

    if [[ "$err_output" =~ "Error" || "$err_output" =~ "fail" ]]; then
        echo -e "  \033[1;33m[Metadata Warning]\033[0m Failed to copy original attributes into $(basename "$target_file")."
        echo -e "                     Reason: $(echo "$err_output" | head -n 1)"
        echo -e "                     Preserving sidecar JSON for future re-application."
    elif validate_metadata_stamp "$target_file"; then
        verified=true
    fi

    finalize_metadata_sidecar "$source_json" "$target_file" "$verified"
    return 0
}

# Fetch the XMP Description field safely for validation auditing
get_metadata_description() {
    local target_file="$1"
    if command -v exiftool &> /dev/null; then
        exiftool -q -q -s3 -XMP:Description "$target_file" 2>/dev/null || echo ""
    else
        echo ""
    fi
}

# Order- and whitespace-proof validation of stamp + deterministic envelope + JSON structure
validate_metadata_stamp() {
    local target_file="$1"
    local expected_stamp="Created with convertMedia.sh"
    local actual_desc

    actual_desc=$(get_metadata_description "$target_file")
    if [[ -z "$actual_desc" ]]; then
        return 1
    fi

    if [[ "$actual_desc" != *"$expected_stamp"* ]]; then
        return 1
    fi

    # Legacy plain stamp without v1 envelope remains valid for older conversions
    if [[ "$actual_desc" != *"[convertMedia:meta:v1|"* ]]; then
        return 0
    fi

    # Check both start header close ']' and deterministic end marker '[/convertMedia:meta]'
    if [[ "$actual_desc" != *"[/convertMedia:meta]" ]]; then
        return 1
    fi

    local after_prefix="${actual_desc#*\[convertMedia:meta:v1|}"
    if [[ "$after_prefix" != *"]"* ]]; then
        return 1
    fi

    local payload_body="${after_prefix#*]}"
    local json_blob="${payload_body%\[/convertMedia:meta]}"

    if [[ -z "$json_blob" ]]; then
        return 1
    fi

    if command -v python3 &> /dev/null; then
        printf '%s' "$json_blob" | python3 -c '
import json, sys
try:
    obj = json.load(sys.stdin)
    sys.exit(0 if isinstance(obj, dict) else 1)
except Exception:
    sys.exit(1)
' >/dev/null 2>&1
        return $?
    fi

    # Fallback structural check if python3 is unavailable
    local trimmed
    trimmed=$(printf '%s' "$json_blob" | tr -d '[:space:]')
    [[ "$trimmed" == "{"*"}" ]]
}
