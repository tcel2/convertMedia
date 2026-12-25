#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is an engine library component and must be sourced."
    exit 1
fi

export CURRENT_AVIF_FILE=""
export CURRENT_WEBP_FILE=""

# Helper: Detect whether input contains multiple frames / animation
is_input_animated() {
    local target_file="$1"
    if declare -F check_if_animated >/dev/null 2>&1; then
        [[ "$(check_if_animated "$target_file")" == "true" ]]
        return $?
    fi
    local nb_frames
    nb_frames=$(ffprobe -v error -select_streams v:0 -count_packets -show_entries stream=nb_read_packets -of default=noprint_wrappers=1:nokey=1 "$target_file" 2>/dev/null | head -n 1 | tr -d '[:space:]')
    if [[ "${nb_frames:-0}" =~ ^[0-9]+$ ]] && [ "$nb_frames" -gt 1 ]; then
        return 0
    fi
    return 1
}

# WebP Encoding Worker
encode_webp() {
    local input_file="$1"
    local output_file="$2"
    local byte_count=0
    
    CURRENT_WEBP_FILE="$output_file"
    log_message "[WebP Encode Task]"
    
    local webp_codec="libwebp"
    local -a webp_extra_args=()
    if is_input_animated "$input_file"; then
        webp_codec="libwebp_anim"
        webp_extra_args=(-loop 0)
    fi

    if ffmpeg -y -i "$input_file" -c:v "$webp_codec" "${webp_extra_args[@]}" -pix_fmt yuva420p -quality "$QUALITY_WEBP_IMG" "$output_file" >> "$LOG_FILE" 2>&1; then
        if [[ -f "$output_file" ]]; then
            byte_count=$(wc -c < "$output_file" | tr -d '[:space:]')
        fi
    fi
    echo "${byte_count:-0}"
}

# Helper: True Pixel-Level Transparency Scanner (for source media inputs)
verify_pixel_transparency() {
    local target_file="$1"
    
    # Run structural check first to see if an alpha-capable pixel format exists
    local pix_fmt
    pix_fmt=$(ffprobe -v error -select_streams v:0 -show_entries stream=pix_fmt -of default=noprint_wrappers=1:nokey=1 "$target_file" 2>/dev/null | head -n 1 || echo "none")
    if [[ ! "$pix_fmt" =~ (rgba|bgra|argb|abgr|yuva|ya8|ya16|gbrap|pal8) ]]; then
        echo "false"
        return
    fi

    # Execute deep pixel-level content check via alphaextract + signalstats YMIN (< 255 means non-opaque pixels exist)
    local min_alpha
    set +e
    min_alpha=$(ffmpeg -v error -i "$target_file" -vf "alphaextract,signalstats,metadata=print:key=lavfi.signalstats.YMIN:file=-" -f null - 2>/dev/null | awk -F= '/lavfi\.signalstats\.YMIN=/{if ($2+0 < 255) {print $2; exit}}')
    set -e
    
    if [[ -n "$min_alpha" ]]; then
        echo "true"
    else
        echo "false"
    fi
}

# Core AVIF Encoding Worker (Single-pass for opaque stills & animated media)
encode_avif() {
    local input_file="$1"
    local output_file="$2"
    local crf_value="$3"
    
    local byte_count=0
    local is_animated="false"
    if is_input_animated "$input_file"; then
        is_animated="true"
    fi
    
    local target_qp=$(( crf_value ))
    if [ "$target_qp" -lt 0 ]; then target_qp=0; fi
    if [ "$target_qp" -gt 63 ]; then target_qp=63; fi

    local raw_fps fps_val
    raw_fps=$(ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate -of default=noprint_wrappers=1:nokey=1 "$input_file" 2>/dev/null | head -n 1 || echo "24/1")
    if [[ "$raw_fps" =~ / ]]; then
        local num=${raw_fps%/*}
        local den=${raw_fps#*/}
        if [ "${den:-0}" -gt 0 ]; then fps_val=$((num / den)); fi
    fi
    fps_val=${fps_val:-24}
    if [ "$fps_val" -lt 1 ]; then fps_val=1; fi

    local fmt_lower="${REAL_FORMAT,,}"
    CURRENT_AVIF_FILE="$output_file"
    log_message "[AVIF Encode Task]"
    
    if [[ "$is_animated" == "false" && ( "$fmt_lower" == "png" || "$fmt_lower" == "jpg" || "$fmt_lower" == "jpeg" ) ]]; then
        avifenc --speed "$PRESET_AVIF" --min "$target_qp" --max "$target_qp" --minalpha "$target_qp" --maxalpha "$target_qp" "$input_file" "$output_file" >> "$LOG_FILE" 2>&1 || true
    else
        ffmpeg -y -i "$input_file" -strict -1 -f yuv4mpegpipe -pix_fmt yuv420p - 2>> "$LOG_FILE" | \
        avifenc --speed "$PRESET_AVIF" --fps "$fps_val" --min "$target_qp" --max "$target_qp" --stdin "$output_file" >> "$LOG_FILE" 2>&1 || true
    fi

    if [[ -f "$output_file" ]]; then
        byte_count=$(wc -c < "$output_file" | tr -d '[:space:]')
    fi

    echo "${byte_count:-0}"
}
