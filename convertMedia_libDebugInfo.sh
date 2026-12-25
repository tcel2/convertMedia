#!/usr/bin/env bash

if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a debug library component and must be sourced."
    exit 1
fi

dbg_probe_cmd_version() {
    local label="$1"
    local bin_name="$2"
    shift 2
    local bin_path
    bin_path=$(command -v "$bin_name" 2>/dev/null || true)
    if [[ -z "$bin_path" ]]; then
        printf "  %-18s : MISSING (not in PATH)\n" "$label"
        return 0
    fi
    local ver_line
    ver_line=$("$bin_name" "$@" 2>&1 | head -n 1 | tr -d '\r')
    printf "  %-18s : %s (%s)\n" "$label" "${ver_line:-installed}" "$bin_path"
}

dbg_probe_ffmpeg_codecs() {
    if ! command -v ffmpeg &>/dev/null; then
        echo "  FFmpeg Encoders    : unavailable (ffmpeg missing)"
        return 0
    fi
    local enc_list found=() codec
    enc_list=$(ffmpeg -hide_banner -encoders 2>/dev/null || true)
    for codec in libwebp libwebp_anim libsvtav1 libaom-av1 librav1e; do
        if grep -qw "$codec" <<< "$enc_list"; then
            found+=("$codec")
        fi
    done
    printf "  %-18s : %s\n" "FFmpeg Encoders" "${found[*]:-none detected}"
}

print_dbg_env_info() {
    local script_dir="${1:-${SCRIPT_DIR:-$(pwd)}}"
    local termux_ver="${TERMUX_VERSION:-not set}"
    local termux_pkg="${TERMUX_APP__PACKAGE_NAME:-}"
    local runtime_env="Standard POSIX / Linux"
    if [[ -n "${TERMUX_VERSION:-}" || "${PREFIX:-}" == *"com.termux"* ]]; then
        runtime_env="Termux on Android (${termux_ver}${termux_pkg:+, $termux_pkg})"
    fi

    echo "========================================="
    echo "  convertMedia ENVIRONMENT & DEBUG INFO"
    echo "========================================="
    echo "[Runtime & Terminal]"
    printf "  %-18s : %s\n" "Environment" "$runtime_env"
    printf "  %-18s : %s (%s)\n" "Bash" "${BASH_VERSION:-unknown}" "${BASH:-$(command -v bash 2>/dev/null || echo unknown)}"
    printf "  %-18s : %s\n" "OS / Kernel" "$(uname -srmo 2>/dev/null || uname -a)"
    printf "  %-18s : TERM=%s | TERM_PROGRAM=%s | COLORTERM=%s\n" "Terminal" "${TERM:-unset}" "${TERM_PROGRAM:-unset}" "${COLORTERM:-unset}"
    printf "  %-18s : %s\n" "Shell / Prefix" "${SHELL:-unset} | PREFIX=${PREFIX:-unset}"
    printf "  %-18s : %s\n" "Working Dir" "$(pwd)"
    printf "  %-18s : %s\n" "Script Dir" "$script_dir"
    printf "  %-18s : %s\n" "PATH" "${PATH:-unset}"

    echo ""
    echo "[Core Media Dependencies]"
    dbg_probe_cmd_version "ffmpeg" "ffmpeg" -version
    dbg_probe_ffmpeg_codecs
    dbg_probe_cmd_version "ffprobe" "ffprobe" -version
    dbg_probe_cmd_version "exiftool" "exiftool" -ver
    dbg_probe_cmd_version "avifenc" "avifenc" --version

    echo ""
    echo "[Auxiliary & Termux Utilities]"
    dbg_probe_cmd_version "patch" "patch" --version
    dbg_probe_cmd_version "python3" "python3" --version
    dbg_probe_cmd_version "find" "find" --version
    dbg_probe_cmd_version "termux-media-scan" "termux-media-scan" --help
    dbg_probe_cmd_version "termux-tts-speak" "termux-tts-speak" --help

    echo ""
    echo "[Active Configuration Snapshot]"
    printf "  %-18s : MIN_SAVINGS=%s%% | PRESET_AVIF=%s\n" "Thresholds" "${MIN_SAVINGS_PERCENT:-unset}" "${PRESET_AVIF:-unset}"
    printf "  %-18s : AVIF_IMG=%s | AVIF_GIF=%s | WEBP_IMG=%s\n" "Qualities" "${QUALITY_AVIF_IMG:-unset}" "${QUALITY_AVIF_GIF:-unset}" "${QUALITY_WEBP_IMG:-unset}"
    printf "  %-18s : RECURSIVE=%s | TTS=%s (min %ss)\n" "Runtime Flags" "${RECURSIVE_MODE:-unset}" "${ENABLE_TTS:-unset}" "${TTS_MIN_DURATION:-unset}"
    printf "  %-18s : IGNORE_META=%s | IGNORE_WEBP=%s | DEEPSCAN=%s\n" "Scan / Meta" "${IGNORE_ORIG_METADATA:-unset}" "${IGNORE_BIG_WEBP:-unset}" "${BIG_WEBP_DEEPSCAN:-unset}"
    echo "========================================="
}
