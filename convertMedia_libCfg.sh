#!/usr/bin/env bash

# Prevent direct execution
if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a configuration library component and must be sourced."
    exit 1
fi

# --- CONFIGURATION DEFAULTS ---
export MIN_SAVINGS_PERCENT=5
export QUALITY_AVIF_IMG=22   
export QUALITY_AVIF_GIF=35 #use 32 to grant no issues
export PRESET_AVIF=6
export QUALITY_WEBP_IMG=80
export LOG_FILE="convertMedia.sh.log"
export TRASH_DIR=".trash"
export RECURSIVE_MODE=false
export ENABLE_TTS=${ENABLE_TTS:-true}
export TTS_MIN_DURATION=${TTS_MIN_DURATION:-10}

# Added toggle to explicitly control original file metadata preservation
export IGNORE_ORIG_METADATA=${IGNORE_ORIG_METADATA:-false}

# Bloated / oversized WebP detection defaults
export IGNORE_BIG_WEBP=${IGNORE_BIG_WEBP:-false}
export BIG_WEBP_DEEPSCAN=${BIG_WEBP_DEEPSCAN:-false}
export WEBP_MIN_SCAN_BYTES=${WEBP_MIN_SCAN_BYTES:-102400}
export WEBP_MAX_BPP_X100=${WEBP_MAX_BPP_X100:-80}
