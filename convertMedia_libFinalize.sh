#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a finalization library component and must be sourced."
    exit 1
fi

finalize_single_winner() {
    local source_file="$1"
    local target_file="$2"
    local discard_file="$3"
    local metadata_note="$4"
    local info_file="$5"
    local real_format="$6"
    local orig_size="$7"
    local avif_log_size="$8"
    local webp_log_size="$9"
    local winning_label="${10}"
    local winner_bytes="${11}"
    local delete_originals="${12}"
    local source_meta_json="${13:-${SOURCE_META_JSON:-}}"

    if [[ -n "$discard_file" && -f "$discard_file" ]]; then
        rm -f "$discard_file"
    fi

    apply_conversion_metadata "$source_file" "$target_file" "$metadata_note" "$source_meta_json"
    touch -r "$source_file" "$target_file"
    write_transaction_info "$info_file" "$source_file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "$winning_label"
    touch -r "$source_file" "$info_file"
    record_media_scan_path "$target_file"

    if [ "$delete_originals" = true ]; then
        rm -f "$source_file"
        record_media_scan_path "$source_file"
    fi
    print_winner_msg "$winning_label" "$winner_bytes" "$delete_originals"
}

finalize_dual_winners() {
    local source_file="$1"
    local avif_target="$2"
    local webp_target="$3"
    local metadata_note="$4"
    local info_file="$5"
    local real_format="$6"
    local orig_size="$7"
    local avif_size="$8"
    local webp_size="$9"
    local avif_log_size="${10}"
    local webp_log_size="${11}"
    local delete_originals="${12}"
    local source_meta_json="${13:-${SOURCE_META_JSON:-}}"

    apply_conversion_metadata "$source_file" "$avif_target" "$metadata_note" "$source_meta_json"
    apply_conversion_metadata "$source_file" "$webp_target" "$metadata_note" "$source_meta_json"

    if ! validate_metadata_stamp "$avif_target" || ! validate_metadata_stamp "$webp_target"; then
        log_message "[Metadata Notice] Metadata verification failed or was skipped by host wrapper container restrictions."
    fi

    touch -r "$source_file" "$avif_target"
    touch -r "$source_file" "$webp_target"
    write_transaction_info "$info_file" "$source_file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "BOTH_AVIF_WEBP"
    touch -r "$source_file" "$info_file"
    record_media_scan_path "$avif_target"
    record_media_scan_path "$webp_target"

    if [ "$delete_originals" = true ]; then
        rm -f "$source_file"
        record_media_scan_path "$source_file"
    fi
    print_winner_msg "AVIF and WebP" "AVIF: $avif_size / WebP: $webp_size" "$delete_originals"
}

finalize_original_winner() {
    local source_file="$1"
    local renamed_file="$2"
    local avif_target="$3"
    local webp_target="$4"
    local keep_file="$5"
    local real_format="$6"
    local orig_size="$7"
    local avif_log_size="$8"
    local webp_log_size="$9"

    write_transaction_info "$keep_file" "$source_file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "ORIGINAL"
    touch -r "$source_file" "$keep_file"

    if [[ -n "$avif_target" && -f "$avif_target" ]]; then rm -f "$avif_target"; fi
    if [[ -n "$webp_target" && -f "$webp_target" ]]; then rm -f "$webp_target"; fi

    if [ -f "$source_file" ]; then
        mv "$source_file" "$renamed_file"
        record_media_scan_path "$source_file"
        record_media_scan_path "$renamed_file"
        write_transaction_info "$keep_file" "$renamed_file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "ORIGINAL"
        touch -r "$renamed_file" "$keep_file"
    fi
    print_original_winner_msg "$MIN_SAVINGS_PERCENT" "$keep_file"
}
