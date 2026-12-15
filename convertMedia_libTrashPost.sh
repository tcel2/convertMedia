#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a trash validator module and must be sourced."
    exit 1
fi

execute_trash_sweep_generic() {
    echo -e "\033[1;34m=========================================\033[0m"
    if [ "${DRY_RUN_MODE:-false}" = true ]; then
        echo -e "\033[1;33m  DRY-RUN: ORIGINAL FILE TRASH SWEEP     \033[0m"
    else
        echo -e "\033[1m  STANDALONE ORIGINAL FILE TRASH SWEEP   \033[0m"
    fi
    echo -e "  Targeting alternatives into: \033[32m${TRASH_DIR}/\033[0m"
    echo -e "  Scan Scope: $( [ "${RECURSIVE_MODE:-false}" = true ] && echo "\033[36mRecursive\033[0m" || echo "\033[33mCurrent directory only\033[0m" )"
    echo -e "\033[1;34m=========================================\033[0m"
    echo "Scanning work folders for ledger items..."
    
    local depth_args=()
    if [ "${RECURSIVE_MODE:-false}" != true ]; then
        depth_args=(-maxdepth 1)
    fi

    local find_info=( . "${depth_args[@]}" -type f -name "*.convertMedia_info.txt" ! -path "./${TRASH_DIR}/*" -print0 )
    local find_keep=( . "${depth_args[@]}" -type f -name "*.convertMedia_KEEP.txt" ! -path "./${TRASH_DIR}/*" -print0 )

    local info_files=()
    local keep_files=()
    mapfile -d '' info_files < <(find "${find_info[@]}")
    mapfile -d '' keep_files < <(find "${find_keep[@]}")
    
    local processed_ledgers=${#info_files[@]}
    local fallback_ledgers=${#keep_files[@]}
    
    local count_single_avif=0
    local count_single_webp=0
    local count_dual_keep_all=0
    
    local trashed_single_avif=0
    local trashed_single_webp=0
    local trashed_dual_keep_all=0
    
    local ledgers_trashed_count=0
    local missing_conversion_count=0
    
    local info_path source_file winning_format base_path
    local has_avif has_webp
    
    for info_path in "${info_files[@]}"; do
        if [ ! -f "$info_path" ]; then continue; fi
        
        source_file=$(grep "^source_file" "$info_path" | cut -d':' -f2- | xargs)
        winning_format=$(grep "^winning_format" "$info_path" | cut -d':' -f2- | xargs)
        
        case "$winning_format" in
            "AVIF")             count_single_avif=$((count_single_avif + 1)) ;;
            "WebP")             count_single_webp=$((count_single_webp + 1)) ;;
            "BOTH_AVIF_WEBP")   count_dual_keep_all=$((count_dual_keep_all + 1)) ;;
        esac
        
        if [[ -f "$source_file" && "$winning_format" != "ORIGINAL" ]]; then
            base_path="${source_file%.*}"
            has_avif=false
            has_webp=false
            
            # Check AVIF files
            if [[ -f "${base_path}.avif" ]]; then
                if validate_metadata_stamp "${base_path}.avif" || [ "${IGNORE_ORIG_METADATA:-false}" = true ]; then
                    has_avif=true
                elif [[ -f "$info_path" ]]; then
                    has_avif=true
                fi
            elif [[ -f "${base_path}_ani.avif" ]]; then
                if validate_metadata_stamp "${base_path}_ani.avif" || [ "${IGNORE_ORIG_METADATA:-false}" = true ]; then
                    has_avif=true
                elif [[ -f "$info_path" ]]; then
                    has_avif=true
                fi
            fi
            
            # Check WebP files
            if [[ -f "${base_path}.webp" ]]; then
                if validate_metadata_stamp "${base_path}.webp" || [ "${IGNORE_ORIG_METADATA:-false}" = true ]; then
                    has_webp=true
                elif [[ -f "$info_path" ]]; then
                    has_webp=true
                fi
            fi
            
            if [ "$has_avif" = false ] && [ "$has_webp" = false ]; then
                echo -e "  \033[1;31m[Warning]\033[0m Converted asset missing or metadata invalid for $source_file! Retaining original."
                missing_conversion_count=$((missing_conversion_count + 1))
            else
                archive_to_trash "$source_file"
                case "$winning_format" in
                    "AVIF")             trashed_single_avif=$((trashed_single_avif + 1)) ;;
                    "WebP")             trashed_single_webp=$((trashed_single_webp + 1)) ;;
                    "BOTH_AVIF_WEBP")   trashed_dual_keep_all=$((trashed_dual_keep_all + 1)) ;;
                esac
            fi
        fi
        
        base_path="${source_file%.*}"
        for meta_sidecar in "${base_path}_metadata.json" "${base_path}_ani_metadata.json"; do
            if [[ -f "$meta_sidecar" ]]; then
                archive_to_trash "$meta_sidecar"
                ledgers_trashed_count=$((ledgers_trashed_count + 1))
            fi
        done

        archive_to_trash "$info_path"
        ledgers_trashed_count=$((ledgers_trashed_count + 1))
    done
    
    local log_moved=0
    if [ -f "$LOG_FILE" ]; then
        if [ "${DRY_RUN_MODE:-false}" = true ] || log_moved=1; then
            if [ "${DRY_RUN_MODE:-false}" = false ]; then
                mkdir -p "${TRASH_DIR}"
                mv "$LOG_FILE" "${TRASH_DIR}/${LOG_FILE}"
            fi
            log_moved=1
        fi
    fi
    
    local total_files_trashed=$((trashed_single_avif + trashed_single_webp + trashed_dual_keep_all))
    local total_assets_moved=$((total_files_trashed + log_moved))
    local total_trash_payload=$((total_assets_moved + ledgers_trashed_count))

    echo -e "\033[1;34m-----------------------------------------\033[0m"
    echo -e "\033[1m  SWEEP TRANSACTION METRICS REPORT\033[0m"
    echo -e "\033[1;34m-----------------------------------------\033[0m"
    echo -e "  \033[1;32m[+] Optimization Successes Found :\033[0m $processed_ledgers"
    echo -e "      ├── Single AVIF Variants Kept : $count_single_avif"
    echo -e "      ├── Single WebP Variants Kept : $count_single_webp"
    echo -e "      └── Dual-Format Overlays Kept : $count_dual_keep_all (--keep-all pairs)"
    echo ""
    if [ "$missing_conversion_count" -gt 0 ]; then
        echo -e "  \033[1;31m[!] Broken Transactions Flagged  :\033[0m $missing_conversion_count (Converted files missing)"
    fi
    echo -e "  \033[1;33m[*] Workspace Fallbacks Retained :\033[0m $fallback_ledgers"
    echo -e "      └── Originals that beat compression targets (unmodified)"
    echo -e "\033[1;34m-----------------------------------------\033[0m"
    echo -e "  \033[1mARCHIVE SUMMARY (FILES MOVED TO TRASH)\033[0m"
    echo -e "\033[1;34m-----------------------------------------\033[0m"
    echo -e "  Original Media Files Moved  : $total_files_trashed"
    echo -e "      ├── Single AVIF Originals     : $trashed_single_avif"
    echo -e "      ├── Single WebP Originals     : $trashed_single_webp"
    echo -e "      └── Dual-Format Originals     : $trashed_dual_keep_all"
    echo -e "  Transaction Ledger Sheets   : $ledgers_trashed_count"
    if [ "$log_moved" -eq 1 ]; then
        echo -e "  Active Session Logs Moved   : 1 ($LOG_FILE)"
    fi
    echo -e "  \033[1;32mTotal Absolute File Delta   :\033[0m \033[1m+$total_trash_payload files added to ${TRASH_DIR}/\033[0m"
    echo -e "\033[1;34m=========================================\033[0m"
}
