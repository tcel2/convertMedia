#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a metadata sidecar lifecycle component and must be sourced."
    exit 1
fi

# Extract all non-thumbnail metadata with -G1 group prefixes into compact single-line JSON
extract_source_metadata_json() {
    local source_file="$1"
    local json_out="$2"

    rm -f "$json_out"
    if [ "${IGNORE_ORIG_METADATA:-false}" = true ]; then
        return 0
    fi
    if ! command -v exiftool &> /dev/null; then
        return 0
    fi

    local raw_json
    raw_json=$(exiftool -j -G1 -struct -a -u \
        --ThumbnailImage --PreviewImage --JpgFromRaw --OtherImage \
        --File:all --System:all \
        "$source_file" 2>/dev/null || echo "")

    if [[ -z "$raw_json" ]]; then
        return 0
    fi

    if command -v python3 &> /dev/null; then
        printf '%s' "$raw_json" | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
    obj = data[0] if isinstance(data, list) and data else (data if isinstance(data, dict) else {})
    skip_exact = {"SourceFile", "ExifTool:ExifToolVersion"}
    skip_tags = ("ThumbnailImage", "PreviewImage", "JpgFromRaw", "OtherImage")
    cleaned = {}
    for k, v in obj.items():
        if k in skip_exact:
            continue
        if any(k == t or k.endswith(":" + t) for t in skip_tags):
            continue
        if k.startswith(("File:", "System:", "ExifTool:")):
            continue
        cleaned[k] = v
    with open(sys.argv[1], "w", encoding="utf-8") as f:
        json.dump(cleaned, f, separators=(",", ":"), ensure_ascii=False)
except Exception:
    sys.exit(1)
' "$json_out" 2>/dev/null || rm -f "$json_out"
    else
        printf '%s\n' "$raw_json" | tr -d '\n\r' > "$json_out"
    fi
}

# Remove temporary source <base>_metadata.json only if it wasn't promoted to a verified winner sidecar
cleanup_source_metadata_json() {
    local source_json="$1"
    if [[ -n "$source_json" && -f "$source_json" && "${KEEP_PROMOTED_META_JSON:-false}" != true ]]; then
        rm -f "$source_json"
    fi
    export KEEP_PROMOTED_META_JSON=false
}

# Promote source JSON to <converted>_metadata.json (verified) or <converted>_keep.json (failed)
finalize_metadata_sidecar() {
    local source_json="$1"
    local converted_file="$2"
    local verified="$3"

    if [[ -z "$source_json" || ! -f "$source_json" ]]; then
        return 0
    fi

    local conv_base="${converted_file%.*}"
    local target_meta="${conv_base}_metadata.json"
    local target_keep="${conv_base}_keep.json"

    if [ "$verified" = true ]; then
        if [[ "$source_json" != "$target_meta" ]]; then
            cp -f "$source_json" "$target_meta"
        else
            export KEEP_PROMOTED_META_JSON=true
        fi
        touch -r "$converted_file" "$target_meta" 2>/dev/null || true
        rm -f "$target_keep"
    else
        if [[ "$source_json" != "$target_keep" ]]; then
            cp -f "$source_json" "$target_keep"
        fi
        touch -r "$converted_file" "$target_keep" 2>/dev/null || true
        if [[ "$source_json" != "$target_meta" ]]; then
            rm -f "$target_meta"
        fi
        log_message "[Metadata Warning] Verification failed for $(basename "$converted_file"); preserved sidecar at $(basename "$target_keep")."
    fi
}
