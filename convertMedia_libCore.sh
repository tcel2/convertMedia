#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a processing library component and must be sourced."
    exit 1
fi

export CURRENT_AVIF_FILE=""
export CURRENT_WEBP_FILE=""
declare -ag MEDIA_SCAN_PATHS=()

record_media_scan_path() {
    local target_path="$1"
    if [[ -n "$target_path" ]]; then
        MEDIA_SCAN_PATHS+=("$target_path")
    fi
}

flush_termux_media_scan() {
    if [ "${DRY_RUN_MODE:-false}" = true ]; then
        MEDIA_SCAN_PATHS=()
        return 0
    fi
    if [ "${#MEDIA_SCAN_PATHS[@]}" -eq 0 ]; then
        return 0
    fi
    if command -v termux-media-scan &> /dev/null; then
        echo "Updating Android MediaStore (${#MEDIA_SCAN_PATHS[@]} path(s))..."
        termux-media-scan "${MEDIA_SCAN_PATHS[@]}" &> /dev/null || true
    fi
    MEDIA_SCAN_PATHS=()
}

cleanup_handler() {
    if command -v print_interrupted_banner &> /dev/null; then
        print_interrupted_banner
    fi
    if [[ -n "${CURRENT_AVIF_FILE:-}" && -f "$CURRENT_AVIF_FILE" ]]; then
        echo "Cleaning up incomplete file: $CURRENT_AVIF_FILE"
        rm -f "$CURRENT_AVIF_FILE"
    fi
    if [[ -n "${CURRENT_WEBP_FILE:-}" && -f "$CURRENT_WEBP_FILE" ]]; then
        echo "Cleaning up incomplete file: $CURRENT_WEBP_FILE"
        rm -f "$CURRENT_WEBP_FILE"
    fi
    
    if [[ -n "${INFO_FILE:-}" && -f "$INFO_FILE" && ! -s "$INFO_FILE" ]]; then
        rm -f "$INFO_FILE"
    fi
    if [[ -n "${KEEP_FILE:-}" && -f "$KEEP_FILE" && ! -s "$KEEP_FILE" ]]; then
        rm -f "$KEEP_FILE"
    fi

    flush_termux_media_scan
    echo "Exiting cleanly."
    exit 130
}

verify_dependencies() {
    local missing_dep=0
    
    if ! command -v ffmpeg &> /dev/null; then
        echo "Error: ffmpeg is not installed or not in your PATH."
        missing_dep=1
    fi
    if ! command -v ffprobe &> /dev/null; then
        echo "Error: ffprobe is not installed or not in your PATH."
        missing_dep=1
    fi
    if ! command -v exiftool &> /dev/null; then
        echo "Error: exiftool is not installed or not in your PATH."
        echo "       Please run: pkg install exiftool -y  (or system equivalent)."
        missing_dep=1
    fi
    if ! command -v avifenc &> /dev/null; then
        echo "Error: avifenc is not installed or not in your PATH."
        echo "       Please run: sudo apt install libavif-bin -y (or pkg install libavif)."
        missing_dep=1
    fi

    if [ "$missing_dep" -eq 1 ]; then
        exit 1
    fi
}

calculate_eta() {
    local start_time=$1
    local current_idx=$2
    local total_files=$3
    
    local end_time=$(date +%s)
    local elapsed_total=$((end_time - start_time))
    local avg_time_per_file=$((elapsed_total / current_idx))
    local files_remaining=$((total_files - current_idx))
    local est_remaining_time=$((files_remaining * avg_time_per_file))
    
    local eta_min=$((est_remaining_time / 60))
    local eta_sec=$((est_remaining_time % 60))
    
    if [ "$files_remaining" -gt 0 ]; then
        echo " Progress: $(( (current_idx * 100) / total_files ))% complete | Est. Time Left: ${eta_min}m ${eta_sec}s"
    else
        echo " Progress: 100% complete!"
    fi
}

check_if_animated() {
    local target_media="$1"
    local frame_count
    frame_count=$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of default=noprint_wrappers=1:nokey=1 "$target_media" 2>/dev/null | head -n 1 | tr -d '[:space:]' || echo "1")
    
    if [[ "$frame_count" =~ ^[0-9]+$ ]] && [ "$frame_count" -gt 1 ]; then
        echo "true"
        return 0
    fi
    
    if [[ -z "$frame_count" || "$frame_count" == "N/A" || "$frame_count" == "unknown" ]]; then
        local frame_test
        set +e
        frame_test=$(ffprobe -v error -select_streams v:0 -show_entries packet=pts -of default=noprint_wrappers=1:nokey=1 "$target_media" 2>/dev/null | head -n 2 | wc -l | tr -d '[:space:]')
        set -e
        if [[ "${frame_test:-0}" =~ ^[0-9]+$ ]] && [ "$frame_test" -gt 1 ]; then
            echo "true"
            return 0
        fi
    fi
    echo "false"
    return 0
}

prompt_post_conversion_trash() {
    local delete_originals_flag=$1
    local recursive_flag=${2:-false}
    if [ "$delete_originals_flag" = false ]; then
        echo ""
        read -r -p "Would you like to run the trash sweep to clear original files and logs now? (y/N): " response
        if [[ "$response" =~ ^([yY][eE][sS]|[yY])$ ]]; then
            echo "Re-invoking engine with cleanup instructions..."
            if [ "$recursive_flag" = true ]; then
                exec bash "$0" --trash -r
            else
                exec bash "$0" --trash
            fi
        else
            echo "Keeping converted originals and logs in their current directories."
        fi
    fi
}

notify_tts_completion() {
    local elapsed_seconds=${1:-0}
    local message="${2:-termux: conversion completed}"
    local min_duration=${TTS_MIN_DURATION:-10}

    if [ "${ENABLE_TTS:-true}" != true ]; then
        return 0
    fi
    if [ "${DRY_RUN_MODE:-false}" = true ]; then
        return 0
    fi
    if [ "$elapsed_seconds" -le "$min_duration" ]; then
        return 0
    fi
    if command -v termux-tts-speak &> /dev/null; then
        termux-tts-speak "$message" &> /dev/null || true
    fi
}
