#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a logging library component and must be sourced."
    exit 1
fi

initialize_log() {
    echo "=== Conversion Started Log: $(date) ===" > "$LOG_FILE"
}

log_message() {
    local message_content=$1
    echo "$message_content" >> "$LOG_FILE"
}

# The single truth ledger mechanism tracking every asset optimization transaction
write_transaction_info() {
    local target_info_file=$1
    local source_media=$2
    local media_format=$3
    local orig_bytes=$4
    local avif_bytes=$5
    local webp_bytes=$6
    local winning_format=$7

    {
        echo "[convertMedia Transaction Report]"
        echo "source_file    : $source_media"
        echo "detected_codec : $media_format"
        echo "original_bytes : $orig_bytes"
        echo "avif_bytes     : $avif_bytes"
        echo "webp_bytes     : $webp_bytes"
        echo "winning_format : $winning_format"
        echo "timestamp      : $(date '+%Y-%m-%d %H:%M:%S')"
    } > "$target_info_file"
}
