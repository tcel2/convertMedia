#!/usr/bin/env bash

# Prevent direct execution
if [[ "${BASH_SOURCE}" == "${0}" ]]; then
    echo "Error: This script is a bloated-WebP inspection library and must be sourced."
    exit 1
fi

inspect_webp_container() {
    local target="$1"
    python3 - "$target" <<'PY'
import struct, sys

path = sys.argv[1]
try:
    with open(path, "rb") as f:
        header = f.read(12)
        if len(header) < 12 or header[:4] != b"RIFF" or header[8:12] != b"WEBP":
            print("unknown 0 0 0 0")
            sys.exit(0)
        f.seek(0, 2)
        total_size = f.tell()
        f.seek(12)
        codec = "unknown"
        width = 0
        height = 0
        frames = 0
        meta_bytes = 0
        while f.tell() + 8 <= total_size:
            ch = f.read(8)
            if len(ch) < 8:
                break
            fourcc, clen = struct.unpack("<4sI", ch)
            cstart = f.tell()
            if fourcc == b"VP8X" and clen >= 10:
                data = f.read(10)
                w1, w2, w3, h1, h2, h3 = data[4:10]
                width = 1 + (w1 | (w2 << 8) | (w3 << 16))
                height = 1 + (h1 | (h2 << 8) | (h3 << 16))
            elif fourcc == b"VP8 " and clen >= 10:
                if codec == "unknown":
                    codec = "vp8"
                data = f.read(10)
                if width == 0 and data[3:6] == b"\x9d\x01\x2a":
                    w_raw, h_raw = struct.unpack("<HH", data[6:10])
                    width = w_raw & 0x3FFF
                    height = h_raw & 0x3FFF
                if frames == 0:
                    frames = 1
            elif fourcc == b"VP8L" and clen >= 5:
                if codec == "unknown":
                    codec = "vp8l"
                data = f.read(5)
                if width == 0 and data[0] == 0x2F:
                    bits = struct.unpack("<I", data[1:5])[0]
                    width = 1 + (bits & 0x3FFF)
                    height = 1 + ((bits >> 14) & 0x3FFF)
                if frames == 0:
                    frames = 1
            elif fourcc == b"ANMF":
                frames += 1
            elif fourcc in (b"EXIF", b"XMP ", b"ICCP"):
                meta_bytes += clen + 8
            f.seek(cstart + clen + (clen & 1))
        if frames == 0:
            frames = 1
        print(f"{codec} {width} {height} {frames} {meta_bytes}")
except Exception:
    print("unknown 0 0 0 0")
PY
}

is_webp_bloated_candidate() {
    local file="$1"
    local min_bytes="${WEBP_MIN_SCAN_BYTES:-102400}"
    local max_bpp_x100="${WEBP_MAX_BPP_X100:-80}"
    local deepscan="${BIG_WEBP_DEEPSCAN:-false}"

    WEBP_BLOAT_REASON=""

    if [ ! -f "$file" ]; then
        return 1
    fi

    local file_bytes
    file_bytes=$(wc -c < "$file" | tr -d '[:space:]')
    if [[ ! "$file_bytes" =~ ^[0-9]+$ ]] || [ "$file_bytes" -lt "$min_bytes" ]; then
        return 1
    fi

    local kb=$(( file_bytes / 1024 ))
    local width=0 height=0 codec="unknown" frames=1 meta_bytes=0
    if [ "$deepscan" = true ]; then
        read -r codec width height frames meta_bytes < <(inspect_webp_container "$file")
    else
        local dims
        dims=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$file" 2>/dev/null || echo "")
        if [[ "$dims" =~ ^([0-9]+)x([0-9]+)$ ]]; then
            width="${BASH_REMATCH[1]}"
            height="${BASH_REMATCH[2]}"
        fi
    fi

    local reasons=()
    if [ "$deepscan" = true ]; then
        if [[ "$codec" == "vp8l" ]]; then
            reasons+=("lossless VP8L")
        fi
        if [ "$meta_bytes" -gt 32768 ] && [ $(( meta_bytes * 100 / file_bytes )) -ge 15 ]; then
            reasons+=("oversized metadata ($(( meta_bytes / 1024 ))KB)")
        fi
    fi

    if [ "$width" -gt 0 ] && [ "$height" -gt 0 ]; then
        local pixels=$(( width * height ))
        local effective_pixels=$(( pixels * (frames > 0 ? frames : 1) ))
        local bpp_x100=$(( file_bytes * 100 / effective_pixels ))
        if [ "$bpp_x100" -ge "$max_bpp_x100" ]; then
            local bpp_whole=$(( bpp_x100 / 100 ))
            local bpp_frac=$(printf "%02d" $(( bpp_x100 % 100 )))
            reasons+=("probable low compression/too high quality (${bpp_whole}.${bpp_frac} BPP, ${kb}KB)")
        fi
    elif [ "$file_bytes" -ge 524288 ]; then
        reasons+=("big size (${kb}KB)")
    fi

    if [ "${#reasons[@]}" -gt 0 ]; then
        local IFS=", "
        WEBP_BLOAT_REASON="${reasons[*]}"
        export WEBP_BLOAT_REASON
        return 0
    fi

    return 1
}
