#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a format management library component and must be sourced."
    exit 1
fi

resolve_format_constraints() {
    local format_type="$1"
    local target_file="${2:-}"
    export FORCE_WEBP_ONLY=false

    if [[ "$format_type" == "gif" ]]; then
        export TARGET_CRF="$QUALITY_AVIF_GIF"
        return 0
    fi

    export TARGET_CRF="$QUALITY_AVIF_IMG"

    if [[ -n "$target_file" && -f "$target_file" ]]; then
        if ! is_input_animated "$target_file" && [[ "$(verify_pixel_transparency "$target_file")" == "true" ]]; then
            export FORCE_WEBP_ONLY=true
        fi
    fi
}

evaluate_and_finalize_winners() {
    local file="$1"
    local real_format="$2"
    local orig_size="$3"
    local threshold_size="$4"
    local avif_file="$5"
    local webp_file="$6"
    local avif_size="$7"
    local webp_size="$8"
    local avif_log_size="$9"
    local webp_log_size="${10}"
    local info_file="${11}"
    local keep_file="${12}"
    local delete_originals="${13}"
    local keep_all_conversions="${14}"
    local source_meta_json="${15:-${SOURCE_META_JSON:-}}"

    local metadata_note="Created with convertMedia.sh from original ${real_format^^} with size ${orig_size} bytes."
    local final_avif_target="$avif_file"

    if [ "$avif_size" -gt 0 ] && [ -f "$avif_file" ]; then
        if [[ "$real_format" == "gif" ]] && [ "$(check_if_animated "$file")" = "true" ]; then
            final_avif_target="${avif_file%.avif}_ani.avif"
            mv "$avif_file" "$final_avif_target"
        fi
    fi

    local ext="${file##*.}"
    local base="${file%.*}"
    local renamed_file="${base}_cvMkeepBest.${ext}"
    local is_webp_source=false
    if [[ "${ext,,}" == "webp" ]]; then
        is_webp_source=true
    fi

    if [[ "$real_format" == "gif" ]]; then
        if [ "$avif_size" -gt 0 ] && [ "$avif_size" -le "$threshold_size" ]; then
            finalize_single_winner "$file" "$final_avif_target" "" "$metadata_note" "$info_file"                                    "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size"                                    "AVIF" "$avif_size" "$delete_originals" "$source_meta_json"
        else
            finalize_original_winner "$file" "$renamed_file" "$final_avif_target" "" "$keep_file"                                      "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size"
        fi
        return
    fi

    local avif_valid=false
    local webp_valid=false

    if [ "$avif_size" -gt 0 ] && [ "$avif_size" -le "$threshold_size" ] && [ -f "$final_avif_target" ]; then
        avif_valid=true
    fi
    if [ "$webp_size" -gt 0 ] && [ "$webp_size" -le "$threshold_size" ] && [ -f "$webp_file" ]; then
        webp_valid=true
    fi

    local effective_source="$file"
    if [ "$is_webp_source" = true ] && { [ "$avif_valid" = true ] || [ "$webp_valid" = true ]; }; then
        effective_source=$(stage_original_webp_source "$file")
        if [[ "$webp_file" == "$file" && -f "${base}.tmp.webp" ]]; then
            webp_file="${base}.tmp.webp"
        fi
    fi

    if [ "$keep_all_conversions" = true ]; then
        if [ "$avif_valid" = true ] && [ "$webp_valid" = true ]; then
            finalize_dual_winners "$effective_source" "$final_avif_target" "$webp_file" "$metadata_note" "$info_file"                                   "$real_format" "$orig_size" "$avif_size" "$webp_size"                                   "$avif_log_size" "$webp_log_size" "$delete_originals" "$source_meta_json"
        elif [ "$avif_valid" = true ]; then
            finalize_single_winner "$effective_source" "$final_avif_target" "$webp_file" "$metadata_note" "$info_file"                                    "$real_format" "$orig_size" "$avif_log_size" "0"                                    "AVIF" "$avif_size" "$delete_originals" "$source_meta_json"
        elif [ "$webp_valid" = true ]; then
            finalize_single_winner "$effective_source" "$webp_file" "$final_avif_target" "$metadata_note" "$info_file"                                    "$real_format" "$orig_size" "0" "$webp_log_size"                                    "WebP" "$webp_size" "$delete_originals" "$source_meta_json"
        else
            finalize_original_winner "$file" "$renamed_file" "$final_avif_target" "$webp_file" "$keep_file"                                      "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size"
        fi
    else
        if [ "$avif_valid" = true ] && { [ "$webp_valid" = false ] || [ "$avif_size" -le "$webp_size" ]; }; then
            finalize_single_winner "$effective_source" "$final_avif_target" "$webp_file" "$metadata_note" "$info_file"                                    "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size"                                    "AVIF" "$avif_size" "$delete_originals" "$source_meta_json"
        elif [ "$webp_valid" = true ]; then
            finalize_single_winner "$effective_source" "$webp_file" "$final_avif_target" "$metadata_note" "$info_file"                                    "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size"                                    "WebP" "$webp_size" "$delete_originals" "$source_meta_json"
        else
            finalize_original_winner "$file" "$renamed_file" "$final_avif_target" "$webp_file" "$keep_file"                                      "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size"
        fi
    fi
}
