#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is an engine library component and must be sourced."
    exit 1
fi

export CURRENT_AVIF_FILE=""
export CURRENT_WEBP_FILE=""

# WebP Encoding Worker
encode_webp() {
    local input_file="$1"
    local output_file="$2"
    local byte_count=0
    
    CURRENT_WEBP_FILE="$output_file"
    log_message "[WebP Encode Task]"
    
    if ffmpeg -y -i "$input_file" -c:v libwebp -quality "$QUALITY_WEBP_IMG" "$output_file" >> "$LOG_FILE" 2>&1; then
        if [[ -f "$output_file" ]]; then
            byte_count=$(wc -c < "$output_file" | tr -d '[:space:]')
        fi
    fi
    echo "${byte_count:-0}"
}

# Helper: True Pixel-Level Transparency Scanner
verify_pixel_transparency() {
    local target_file="$1"
    
    # Run structural check first to see if an alpha layer format exists
    local pix_fmt
    pix_fmt=$(ffprobe -v error -select_streams v:0 -show_entries stream=pix_fmt -of default=noprint_wrappers=1:nokey=1 "$target_file" || echo "none")
    if [[ ! "$pix_fmt" =~ [ra] ]]; then
        echo "false"
        return
    fi

    # Execute deep pixel-level content check (Scan frames for alpha values less than 255)
    local scan_output
    set +e
    scan_output=$(ffprobe -v error -f lavfi -i "movie=${target_file},alphaextract,format=gray,metadata=select='lt(val,255)'" -show_entries frame=pkt_pts_time -of csv=p=0 2>/dev/null | head -n 1)
    set -e
    
    if [[ -n "$scan_output" ]]; then
        echo "true"
    else
        echo "false"
    fi
}

# Core AVIF Compiling Orchestrator: Multi-Method Fallback Loop
encode_avif() {
    local input_file="$1"
    local output_file="$2"
    local crf_value="$3"
    
    local byte_count=0
    local base_path="${output_file%.avif}"
    
    # Map the loose CRF constraints cleanly into standard fallback quantizer parameters (0-63 scale)
    local target_qp=$(( crf_value ))
    if [ "$target_qp" -lt 0 ]; then target_qp=0; fi
    if [ "$target_qp" -gt 63 ]; then target_qp=63; fi

    # Determine the original file's target frame rate properties upfront
    local raw_fps fps_val
    raw_fps=$(ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate -of default=noprint_wrappers=1:nokey=1 "$input_file" || echo "24/1")
    if [[ "$raw_fps" =~ / ]]; then
        local num=${raw_fps%/*}
        local den=${raw_fps#*/}
        if [ "${den:-0}" -gt 0 ]; then fps_val=$((num / den)); fi
    fi
    fps_val=${fps_val:-24}
    if [ "$fps_val" -lt 1 ]; then fps_val=1; fi

    # Phase 1: Determine if the original source actually contains valid transparency points
    local original_has_transparency
    original_has_transparency=$(verify_pixel_transparency "$input_file")
    log_message "[Alpha Probe] Original media transparency verified: $original_has_transparency"

    # =========================================================================
    # METHOD 1: Direct Tool Extraction / Pure Native Container Formatting
    # =========================================================================
    CURRENT_AVIF_FILE="$output_file"
    log_message "[Method 1/3 Run] Invoking direct native layout parameters..."
    
    if [[ "$REAL_FORMAT" == "gif" ]]; then
        ffmpeg -y -i "$input_file" -strict -1 -f yuv4mpegpipe -pix_fmt yuva444p - 2>> "$LOG_FILE" | \
        avifenc --speed "$PRESET_AVIF" --fps "$fps_val" --min "$target_qp" --max "$target_qp" --minalpha "$target_qp" --maxalpha "$target_qp" --stdin "$output_file" >> "$LOG_FILE" 2>&1 || true
    else
        avifenc --speed "$PRESET_AVIF" --min "$target_qp" --max "$target_qp" --minalpha "$target_qp" --maxalpha "$target_qp" "$input_file" "$output_file" >> "$LOG_FILE" 2>&1 || true
    fi

    # Evaluate Method 1 results via Pixel-Level Analysis
    if [[ -f "$output_file" && "$original_has_transparency" == "true" ]]; then
        if [[ "$(verify_pixel_transparency "$output_file")" != "true" ]]; then
            log_message "[Method 1/3 Failed] Transparency collapsed to opaque white. Shifting to fallback..."
            mv "$output_file" "${base_path}_fail1of3.avif"
        else
            log_message "[Method 1/3 Succeeded] Verified pixel transparency retained flawlessly."
            echo "$(wc -c < "$output_file" | tr -d '[:space:]')" && return
        fi
    elif [[ -f "$output_file" ]]; then
        log_message "[Method 1/3 Succeeded] Opaque profile baseline optimized cleanly."
        echo "$(wc -c < "$output_file" | tr -d '[:space:]')" && return
    fi

    # =========================================================================
    # METHOD 2: Direct Multi-Stream Mapping Engine (Pure FFmpeg Execution Canvas)
    # =========================================================================
    log_message "[Method 2/3 Run] Falling back to standard single-stream encoding matrix..."
    if [[ "$REAL_FORMAT" == "gif" ]]; then
        ffmpeg -y -i "$input_file" -c:v libaom-av1 -crf "$crf_value" -preset "$PRESET_AVIF" -pix_fmt yuva420p "$output_file" >> "$LOG_FILE" 2>&1 || true
    else
        ffmpeg -y -i "$input_file" -c:v libaom-av1 -crf "$crf_value" -preset "$PRESET_AVIF" "$output_file" >> "$LOG_FILE" 2>&1 || true
    fi

    # Evaluate Method 2 results via Pixel-Level Analysis
    if [[ -f "$output_file" && "$original_has_transparency" == "true" ]]; then
        if [[ "$(verify_pixel_transparency "$output_file")" != "true" ]]; then
            log_message "[Method 2/3 Failed] Filter mapping lost alpha coordinates. Shifting to fallback..."
            mv "$output_file" "${base_path}_fail2of3.avif"
        else
            log_message "[Method 2/3 Succeeded] Verified pixel transparency retained via filtering matrix."
            echo "$(wc -c < "$output_file" | tr -d '[:space:]')" && return
        fi
    elif [[ -f "$output_file" ]]; then
        echo "$(wc -c < "$output_file" | tr -d '[:space:]')" && return
    fi

    # =========================================================================
    # METHOD 3: The Frame-Pipeline Core (FFmpeg Extraction + Global Matrix Sync)
    # =========================================================================
    log_message "[Method 3/3 Run] Final stand: Invoking alternative positional stream mapping..."
    ffmpeg -y -i "$input_file" -strict -1 -f yuv4mpegpipe -pix_fmt yuva444p - 2>> "$LOG_FILE" | \
    avifenc --stdin "$output_file" --speed "$PRESET_AVIF" --fps "$fps_val" --min "$target_qp" --max "$target_qp" >> "$LOG_FILE" 2>&1 || true

    # Final Safeguard Evaluation: Keep the file even if transparency extraction dropped
    if [[ -f "$output_file" ]]; then
        if [[ "$original_has_transparency" == "true" && "$(verify_pixel_transparency "$output_file")" != "true" ]]; then
            log_message "[Engine Warning] All 3 verification passes dropped transparent elements. Retaining Method 3 output as fallback."
        else
            log_message "[Method 3/3 Succeeded] Frame-Pipeline loop locked down transparency details."
        fi
        byte_count=$(wc -c < "$output_file" | tr -d '[:space:]')
    else
        # Critical structural recovery track: rescue closest failed files
        if [[ -f "${base_path}_fail2of3.avif" ]]; then
            mv "${base_path}_fail2of3.avif" "$output_file"
            byte_count=$(wc -c < "$output_file" | tr -d '[:space:]')
        elif [[ -f "${base_path}_fail1of3.avif" ]]; then
            mv "${base_path}_fail1of3.avif" "$output_file"
            byte_count=$(wc -c < "$output_file" | tr -d '[:space:]')
        fi
    fi

    echo "${byte_count:-0}"
}
