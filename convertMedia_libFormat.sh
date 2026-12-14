#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a format management library component and must be sourced."
    exit 1
fi

resolve_format_constraints() {
    local format_type="$1"
    if [[ "$format_type" == "gif" ]]; then
        export TARGET_CRF="$QUALITY_AVIF_GIF"
    else
        export TARGET_CRF="$QUALITY_AVIF_IMG"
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

    local metadata_note="Created with convertMedia.sh from original ${real_format^^} with size ${orig_size} bytes."
    local final_avif_target="$avif_file"

    if [ "$avif_size" -gt 0 ] && [ -f "$avif_file" ]; then
        if [[ "$real_format" == "gif" ]] && [ "$(check_if_animated "$file")" = "true" ]; then
            final_avif_target="${avif_file%.avif}_ani.avif"
            mv "$avif_file" "$final_avif_target"
        fi
    fi

    # Target path for renamed original winner
    local ext="${file##*.}"
    local base="${file%.*}"
    local renamed_file="${base}_cvMkeepBest.${ext}"

    # Handle GIF optimization path separately
    if [[ "$real_format" == "gif" ]]; then
        if [ "$avif_size" -gt 0 ] && [ "$avif_size" -le "$threshold_size" ]; then
            apply_conversion_metadata "$file" "$final_avif_target" "$metadata_note"
            
            touch -r "$file" "$final_avif_target"
            write_transaction_info "$info_file" "$file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "AVIF"
            touch -r "$file" "$info_file"
            if [ "$delete_originals" = true ]; then rm -f "$file"; fi
            print_winner_msg "AVIF" "$avif_size" "$delete_originals"
        else
            write_transaction_info "$keep_file" "$file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "ORIGINAL"
            touch -r "$file" "$keep_file"
            if [ -f "$final_avif_target" ]; then rm -f "$final_avif_target"; fi
            
            # Rename original on the fly
            if [ -f "$file" ]; then
                mv "$file" "$renamed_file"
                # Keep ledger updated with new location
                write_transaction_info "$keep_file" "$renamed_file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "ORIGINAL"
                touch -r "$renamed_file" "$keep_file"
            fi
            print_original_winner_msg "$MIN_SAVINGS_PERCENT" "$keep_file"
        fi
    else
        # Determine separate validities against threshold targets
        local avif_valid=false
        local webp_valid=false

        if [ "$avif_size" -gt 0 ] && [ "$avif_size" -le "$threshold_size" ] && [ -f "$final_avif_target" ]; then
            avif_valid=true
        fi
        if [ "$webp_size" -gt 0 ] && [ "$webp_size" -le "$threshold_size" ] && [ -f "$webp_file" ]; then
            webp_valid=true
        fi

        # --- OPTION 1: Keep All Mode ---
        if [ "$keep_all_conversions" = true ]; then
            if [ "$avif_valid" = true ] && [ "$webp_valid" = true ]; then
                apply_conversion_metadata "$file" "$final_avif_target" "$metadata_note"
                apply_conversion_metadata "$file" "$webp_file" "$metadata_note"
                
                if ! validate_metadata_stamp "$final_avif_target" || ! validate_metadata_stamp "$webp_file"; then
                    log_message "[Metadata Notice] Metadata verification failed or was skipped by host wrapper container restrictions."
                fi

                touch -r "$file" "$final_avif_target"
                touch -r "$file" "$webp_file"
                write_transaction_info "$info_file" "$file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "BOTH_AVIF_WEBP"
                touch -r "$file" "$info_file"
                if [ "$delete_originals" = true ]; then rm -f "$file"; fi
                print_winner_msg "AVIF and WebP" "AVIF: $avif_size / WebP: $webp_size" "$delete_originals"
            
            elif [ "$avif_valid" = true ]; then
                if [ -f "$webp_file" ]; then rm -f "$webp_file"; fi
                apply_conversion_metadata "$file" "$final_avif_target" "$metadata_note"
                touch -r "$file" "$final_avif_target"
                write_transaction_info "$info_file" "$file" "$real_format" "$orig_size" "$avif_log_size" "0" "AVIF"
                touch -r "$file" "$info_file"
                if [ "$delete_originals" = true ]; then rm -f "$file"; fi
                print_winner_msg "AVIF" "$avif_size" "$delete_originals"
            
            elif [ "$webp_valid" = true ]; then
                if [ -f "$final_avif_target" ]; then rm -f "$final_avif_target"; fi
                apply_conversion_metadata "$file" "$webp_file" "$metadata_note"
                touch -r "$file" "$webp_file"
                write_transaction_info "$info_file" "$file" "$real_format" "$orig_size" "0" "$webp_log_size" "WebP"
                touch -r "$file" "$info_file"
                if [ "$delete_originals" = true ]; then rm -f "$file"; fi
                print_winner_msg "WebP" "$webp_size" "$delete_originals"
            
            else
                write_transaction_info "$keep_file" "$file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "ORIGINAL"
                touch -r "$file" "$keep_file"
                if [ -f "$final_avif_target" ]; then rm -f "$final_avif_target"; fi
                if [ -f "$webp_file" ]; then rm -f "$webp_file"; fi
                
                # Rename original on the fly
                if [ -f "$file" ]; then
                    mv "$file" "$renamed_file"
                    write_transaction_info "$keep_file" "$renamed_file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "ORIGINAL"
                    touch -r "$renamed_file" "$keep_file"
                fi
                print_original_winner_msg "$MIN_SAVINGS_PERCENT" "$keep_file"
            fi

        # --- OPTION 2: Standard Dual Competitive Mode (Keep Best Variant) ---
        else
            local best_new_size=0
            local best_new_format="ORIGINAL"

            if [ "$avif_valid" = true ] && { [ "$webp_valid" = false ] || [ "$avif_size" -le "$webp_size" ]; }; then
                best_new_size=$avif_size
                best_new_format="AVIF"
            elif [ "$webp_valid" = true ]; then
                best_new_size=$webp_size
                best_new_format="WebP"
            fi
            
            if [ "$best_new_size" -gt 0 ]; then
                if [ "$best_new_format" == "AVIF" ]; then
                    if [ -f "$webp_file" ]; then rm -f "$webp_file"; fi
                    apply_conversion_metadata "$file" "$final_avif_target" "$metadata_note"
                    touch -r "$file" "$final_avif_target"
                    write_transaction_info "$info_file" "$file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "AVIF"
                    touch -r "$file" "$info_file"
                    if [ "$delete_originals" = true ]; then rm -f "$file"; fi
                    print_winner_msg "AVIF" "$avif_size" "$delete_originals"
                else
                    if [ -f "$final_avif_target" ]; then rm -f "$final_avif_target"; fi
                    apply_conversion_metadata "$file" "$webp_file" "$metadata_note"
                    touch -r "$file" "$webp_file"
                    write_transaction_info "$info_file" "$file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "WebP"
                    touch -r "$file" "$info_file"
                    if [ "$delete_originals" = true ]; then rm -f "$file"; fi
                    print_winner_msg "WebP" "$webp_size" "$delete_originals"
                fi
            else
                write_transaction_info "$keep_file" "$file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "ORIGINAL"
                touch -r "$file" "$keep_file"
                if [ -f "$final_avif_target" ]; then rm -f "$final_avif_target"; fi
                if [ -f "$webp_file" ]; then rm -f "$webp_file"; fi
                
                # Rename original on the fly
                if [ -f "$file" ]; then
                    mv "$file" "$renamed_file"
                    write_transaction_info "$keep_file" "$renamed_file" "$real_format" "$orig_size" "$avif_log_size" "$webp_log_size" "ORIGINAL"
                    touch -r "$renamed_file" "$keep_file"
                fi
                print_original_winner_msg "$MIN_SAVINGS_PERCENT" "$keep_file"
            fi
        fi
    fi
}
